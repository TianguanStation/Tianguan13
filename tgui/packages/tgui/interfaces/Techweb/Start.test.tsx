import { describe, expect, it } from 'bun:test';
import { render } from '@testing-library/react';
import {
  configAtom,
  gameDataAtom,
  gameStaticDataAtom,
  resetStore,
  store,
} from '../../events/store';
import { TechwebStart } from './Start';

describe('TechwebStart', () => {
  it('renders a loading modal instead of crashing when static_data has not arrived yet', () => {
    resetStore();
    store.set(configAtom, {
      interface: { name: 'NtosTechweb', layout: 'grid' },
      status: 2,
      title: 'Nanotrasen Science Hub',
    } as any);
    store.set(gameDataAtom, {
      locked: false,
      stored_research: true,
      nodes: {},
      points: {},
    });
    store.set(gameStaticDataAtom, {});

    const view = render(<TechwebStart />);
    expect(view.container.textContent).toContain('Loading research techweb...');
    view.unmount();
  });
});
