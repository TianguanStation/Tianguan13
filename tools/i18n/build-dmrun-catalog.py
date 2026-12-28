#!/usr/bin/env python3
"""Generate DMRun native per-locale display-name catalogs (i18n/<locale>.json).

DMRun loads `<dme_dir>/i18n/<locale>.json` on boot and hot-reload, using its
`"names"` table (`type_path -> localized display name`) for right-click context
menus (`context_menu.rs`) and world view labels (`view_name`) whenever an atom's
`name` still equals its type's `initial_name`.

We deliberately leave `"text"` empty so DMRun's `Text::render` does not conflict
with `modular_zh`'s `LANG()` and chat/TGUI localization pipeline.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MACRO_RE = re.compile(r"\\+(?:improper|proper)\s*")
PLACEHOLDER_RE = re.compile(r"\{\d+\}")


def clean_display_name(raw: str) -> str:
    text = MACRO_RE.sub("", raw)
    text = text.replace('\\"', '"').replace("\\'", "'")
    return text.strip()


def load_forward_catalog(locale_dir: str) -> dict[str, str]:
    merged: dict[str, str] = {}
    for path in sorted(glob.glob(os.path.join(locale_dir, "*.json"))):
        base = os.path.basename(path)
        if base.startswith("_") or base in ("tgui.json", "ui.json", "manual.json"):
            continue
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        for key, val in data.items():
            if isinstance(val, str):
                merged[key] = val
    return merged


def build_catalog(repo_root: str, locale: str) -> dict[str, dict[str, str]]:
    i18n_root = os.path.join(repo_root, "strings", "i18n")
    with open(os.path.join(i18n_root, "type_vars.json"), encoding="utf-8") as fh:
        type_vars = json.load(fh)
    name_keys: dict[str, str] = type_vars.get("name", {})

    en_catalog = load_forward_catalog(os.path.join(i18n_root, "en"))
    loc_catalog = load_forward_catalog(os.path.join(i18n_root, locale))

    names: dict[str, str] = {}
    for type_path in sorted(name_keys):
        key = name_keys[type_path]
        raw_loc = loc_catalog.get(key)
        if not raw_loc:
            continue
        cleaned_loc = clean_display_name(raw_loc)
        if not cleaned_loc or PLACEHOLDER_RE.search(cleaned_loc):
            continue
        raw_en = en_catalog.get(key)
        if raw_en is not None and cleaned_loc == clean_display_name(raw_en):
            continue
        names[type_path] = cleaned_loc

    return {"names": names, "text": {}}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--locale", default="zh-Hans", help="Target locale (default: zh-Hans)")
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify i18n/<locale>.json is up to date without writing",
    )
    args = parser.parse_args()

    out_path = os.path.join(ROOT, "i18n", f"{args.locale}.json")
    catalog = build_catalog(ROOT, args.locale)
    # Compact-but-deterministic JSON so DMRun parses 33k entries fast and git diffs stay readable.
    rendered = json.dumps(catalog, ensure_ascii=False, indent="\t", sort_keys=True) + "\n"

    if args.check:
        if not os.path.exists(out_path):
            print(f"MISSING: {out_path}", file=sys.stderr)
            return 1
        with open(out_path, encoding="utf-8") as fh:
            current = fh.read()
        if current != rendered:
            print(f"OUT OF DATE: {out_path} (run python3 tools/i18n/build-dmrun-catalog.py)", file=sys.stderr)
            return 1
        print(f"OK: {out_path} ({len(catalog['names'])} names)")
        return 0

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write(rendered)
    print(f"Wrote {out_path}: {len(catalog['names'])} names, {len(rendered)} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
