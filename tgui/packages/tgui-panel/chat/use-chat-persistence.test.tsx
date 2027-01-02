import { afterEach, beforeEach, describe, expect, it, mock } from 'bun:test';
import { act, render } from '@testing-library/react';
import { storage } from 'common/storage';
import { Provider } from 'jotai';
import { store } from '../events/store';
import { settingsLoadedAtom } from '../settings/atoms';
import { chatLoadedAtom, mainPage } from './atom';
import { startChatStateMigration } from './migration';
import { chatRenderer } from './renderer';
import { useChatPersistence } from './use-chat-persistence';

function PersistenceHarness() {
  useChatPersistence();
  return null;
}

describe('tgui-panel chat persistence fallback', () => {
  const origGet = storage.get.bind(storage);
  let pane: HTMLDivElement;

  beforeEach(() => {
    pane = document.createElement('div');
    pane.id = 'chat-pane';
    document.body.appendChild(pane);
  });

  afterEach(() => {
    storage.get = origGet;
    store.set(chatLoadedAtom, false);
    store.set(settingsLoadedAtom, false);
    chatRenderer.loaded = false;
    chatRenderer.page = null;
    chatRenderer.rootNode = null;
    chatRenderer.scrollNode = null;
    chatRenderer.queue = [];
    chatRenderer.messages = [];
    chatRenderer.visibleMessages = [];
    pane.remove();
  });

  it('initializes chatRenderer.page and flushes queued messages when chat-state is missing', async () => {
    storage.get = mock(async () => undefined);
    const root = document.createElement('div');
    pane.appendChild(root);
    chatRenderer.mount(root);
    chatRenderer.processBatch([{ text: 'Early welcome message' }]);
    expect(root.textContent).toBe('');

    store.set(settingsLoadedAtom, true);
    let view: ReturnType<typeof render> | undefined;
    await act(async () => {
      view = render(
        <Provider store={store}>
          <PersistenceHarness />
        </Provider>,
      );
      await new Promise((resolve) => setTimeout(resolve, 20));
    });
    try {
      expect(chatRenderer.page).toBe(mainPage);
      expect(chatRenderer.isReady()).toBeTruthy();
      expect(root.textContent).toContain('Early welcome message');
    } finally {
      view?.unmount();
    }
  });

  it('falls back to mainPage when chat-state has an incompatible version', async () => {
    storage.get = mock(async (key: string) =>
      key === 'chat-state' ? { version: 4, pages: ['main'] } : undefined,
    );
    const root = document.createElement('div');
    pane.appendChild(root);
    chatRenderer.mount(root);
    chatRenderer.processBatch([{ text: 'Version mismatch message' }]);

    store.set(settingsLoadedAtom, true);
    let view: ReturnType<typeof render> | undefined;
    await act(async () => {
      view = render(
        <Provider store={store}>
          <PersistenceHarness />
        </Provider>,
      );
      await new Promise((resolve) => setTimeout(resolve, 20));
    });
    try {
      expect(chatRenderer.page).toBe(mainPage);
      expect(root.textContent).toContain('Version mismatch message');
    } finally {
      view?.unmount();
    }
  });

  it('falls back to mainPage when stored chat-state fails schema validation', () => {
    const root = document.createElement('div');
    pane.appendChild(root);
    chatRenderer.mount(root);
    chatRenderer.loaded = true;
    chatRenderer.processBatch([{ text: 'Invalid schema message' }]);

    startChatStateMigration({ version: 5 } as any);

    expect(chatRenderer.page).toBe(mainPage);
    expect(root.textContent).toContain('Invalid schema message');
  });
});
