import { store } from '../events/store';
import {
  adminTargetsAtom,
  adminVerbsAtom,
  clearCommandBarAtom,
  focusCommandBarAtom,
  hotkeysAtom,
  initializeCommandBarAtom,
  type Target,
  typepathsAtom,
  type Verb,
} from './atoms';

let indexRequest: { url: string; controller?: AbortController } | undefined;

function syncTypepaths(url?: string) {
  if (indexRequest?.url === url) return;
  indexRequest?.controller?.abort();
  indexRequest = undefined;
  store.set(typepathsAtom, []);
  if (typeof url !== 'string' || !url) return;

  const controller =
    typeof AbortController !== 'undefined' ? new AbortController() : undefined;
  const request = { url, controller };
  indexRequest = request;

  // The browser resource can arrive slightly after its mapping. Never retry
  // or install a result for a previous holder, even if the URL is reused.
  const load = async () => {
    for (const delay of [0, 250, 750, 1500]) {
      if (delay) await new Promise((resolve) => setTimeout(resolve, delay));
      if (indexRequest !== request) return;
      try {
        const response = await fetch(url, { signal: controller?.signal });
        if (!response.ok) continue;
        const data = await response.json();
        if (indexRequest === request) {
          store.set(typepathsAtom, Object.keys(data.types));
        }
        return;
      } catch {
        if (indexRequest !== request) return;
      }
    }
    if (indexRequest === request) indexRequest = undefined;
  };
  void load();
}

export function handleVerbsInit(payload: {
  verbs: Verb[];
  typepaths_url?: string;
}) {
  store.set(adminVerbsAtom, payload.verbs || []);
  store.set(initializeCommandBarAtom, (n) => n + 1);
  syncTypepaths(payload.typepaths_url);
}

export function handleAddVerbs(payload: { verbs: Verb[] }) {
  const current = store.get(adminVerbsAtom);
  const newVerbs = payload.verbs || [];
  const existingNames = new Set(current.map((v) => v.name));
  const toAdd = newVerbs.filter((v) => !existingNames.has(v.name));
  if (toAdd.length > 0) {
    store.set(adminVerbsAtom, [...current, ...toAdd]);
  }
}

export function handleRemoveVerbs(payload: {
  names: string[];
  clear_typepaths?: number;
}) {
  if (payload.clear_typepaths) syncTypepaths();
  const current = store.get(adminVerbsAtom);
  const toRemove = new Set(payload.names || []);
  store.set(
    adminVerbsAtom,
    current.filter((v) => !toRemove.has(v.name)),
  );
}

export function handleTargets(payload: { targets: Target[] }) {
  store.set(adminTargetsAtom, payload.targets || []);
}

export function handleFocusCommandBar() {
  store.set(focusCommandBarAtom, (n) => n + 1);
}

export function handleClearCommandBar() {
  store.set(clearCommandBarAtom, (n) => n + 1);
}

export function handleHotkeyMode(payload: { hotkeys?: number }) {
  if (payload.hotkeys != null) {
    store.set(hotkeysAtom, !!payload.hotkeys);
  }
}
