// ZH EDIT ADDITION - I18N
import { afterEach, describe, expect, it } from 'bun:test';
import { fireEvent, render } from '@testing-library/react';
import table from '../../../strings/i18n/tgui_panel_labels.json';
import { panelT, setPanelTranslations } from './i18n';
import { CommandBar } from './verbs/CommandBar';

describe('tgui-panel labels', () => {
  afterEach(() => {
    setPanelTranslations([]);
  });

  it('stays English when the server sends an empty list', () => {
    setPanelTranslations([]);
    expect(panelT('Reconnect')).toBe('Reconnect');
    expect(panelT('Command')).toBe('Command');
    expect(panelT('Characters: {0}', 3)).toBe('Characters: 3');

    const panel = render(<CommandBar />);
    try {
      const modeButton = panel.getByRole('button');
      expect(modeButton.textContent).toBe('Say');
    } finally {
      panel.unmount();
    }
  });

  it('localizes mode button and panel labels while keeping OOC/LOOC English', () => {
    setPanelTranslations(table['zh-Hans']);
    expect(panelT('Reconnect')).toBe('重连');
    expect(panelT('Reconnected')).toBe('已重连');
    expect(panelT('OOC')).toBe('OOC');
    expect(panelT('LOOC')).toBe('LOOC');
    expect(panelT('Characters: {0}', 2)).toBe('角色：2');

    const panel = render(<CommandBar />);
    try {
      const modeButton = panel.getByRole('button');
      expect(modeButton.textContent).toBe('说话');
      fireEvent.click(modeButton);
      expect(modeButton.textContent).toBe('动作');
      fireEvent.click(modeButton);
      expect(modeButton.textContent).toBe('OOC');
      fireEvent.click(modeButton);
      expect(modeButton.textContent).toBe('指令');
    } finally {
      panel.unmount();
    }
  });
});
