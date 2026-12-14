import { afterEach, beforeEach, describe, expect, test } from 'bun:test';

import { configAtom, store } from '../../events/store';
import type { Config } from '../../events/types';
import { resetCatalogOverlay } from '../../i18n/catalog';
import { searchForSupplies } from './helpers';
import type { Supply, SupplyCategory } from './types';

function makePack(id: string) {
  return {
    name: 'Supply kit',
    id,
    desc: 'Crew materials',
    subcategory: 'Tool stores',
    contains: [{ name: 'Pocket widget' }],
  } as Supply;
}

describe('cargo catalog search', () => {
  const packs = Array.from({ length: 52 }, (_, i) => makePack(String(i)));
  const data: SupplyCategory[] = [{ name: 'Medical', packs }];

  beforeEach(() => {
    store.set(configAtom, { locale: 'zh-Hans' } as Config);
  });

  afterEach(() => resetCatalogOverlay());

  test('keeps all distinct ids, including the last page and duplicate titles', () => {
    const found = searchForSupplies(data, ' SUPPLY ');
    expect(found.map((p) => p.id)).toEqual(packs.map((p) => p.id));
    expect(found[51].searchGroup).toBe('Medical');
    expect(packs[0]).not.toHaveProperty('searchGroup');
  });

  test('finds both the translated and original category', () => {
    expect(searchForSupplies(data, '医疗')).toHaveLength(52);
    expect(searchForSupplies(data, 'medical')).toHaveLength(52);
  });

  test('uses supplied contents, subcategory and description', () => {
    for (const term of ['POCKET WIDGET', 'tool stores', 'crew materials']) {
      expect(searchForSupplies(data, term)).toHaveLength(52);
    }
  });

  test('no empty-query results or matches on internal ids', () => {
    const local = [{ name: 'Local', packs: [makePack('not-displayed')] }];
    expect(searchForSupplies(local, 'not-displayed')).toHaveLength(0);
    expect(searchForSupplies(local, '   ')).toHaveLength(0);
  });
});
