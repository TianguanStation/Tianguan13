// ZH EDIT ADDITION - I18N
// tgui-panel is its own bundle without the main TGUI catalog or auto-localization.
// The server sends scoped:tgui_panel_labels in the ready/update payload; anything
// absent (or an empty DM list `[]` on English servers) stays English verbatim.

import { atom, useAtomValue } from 'jotai';
import { useCallback } from 'react';
import { store } from './events/store';

export const panelTranslationsAtom = atom<Record<string, string>>({});

function formatTemplate(
  template: string,
  args: (string | number)[],
): string {
  if (!args.length) {
    return template;
  }
  return template.replace(/\{(\d+)\}/g, (match, index) => {
    const value = args[Number(index)];
    return value === undefined ? match : String(value);
  });
}

/** An empty DM list arrives as `[]`; that and non-objects mean English. */
export function setPanelTranslations(table: unknown): void {
  const next =
    table && typeof table === 'object' && !Array.isArray(table)
      ? (table as Record<string, string>)
      : {};
  store.set(panelTranslationsAtom, next);
}

export function panelT(
  text: string,
  ...args: (string | number)[]
): string {
  const dict = store.get(panelTranslationsAtom);
  return formatTemplate(dict[text] ?? text, args);
}

export function usePanelT() {
  const dict = useAtomValue(panelTranslationsAtom, { store });
  return useCallback(
    (text: string, ...args: (string | number)[]) =>
      formatTemplate(dict[text] ?? text, args),
    [dict],
  );
}
