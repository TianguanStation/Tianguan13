import { afterEach, beforeEach, expect, test } from 'bun:test';
import { configAtom, store } from '../../events/store';
import type { Config } from '../../events/types';
import { mergeCatalogOverlay, resetCatalogOverlay } from '../../i18n/catalog';
import { recipeLookup, usesMaterial } from './recipeLookup';
import type { CraftingData, Recipe } from './types';

const config = store.get(configAtom);

beforeEach(() => {
  store.set(configAtom, { locale: 'zh-Hans' } as Config);
  mergeCatalogOverlay({ 'Miso Soup': '味噌汤', 'Bean Curd': '豆腐' });
});

afterEach(() => {
  resetCatalogOverlay();
  store.set(configAtom, config);
});

const parent = {
  id: 1,
  name: '新大阪日出汤 30u',
  ref: 'sun',
  non_craftable: 1,
  reqs: { 2: 15, 3: 1 },
} as unknown as Recipe;
const soup = {
  id: 2,
  ref: 'miso',
  name: '味噌汤 30u',
  reqs: { 3: 2 },
} as unknown as Recipe;

function menu(recipes: Recipe[] = [parent, soup]) {
  return {
    recipes,
    craftability: {},
    material_occurences: [{ atom_id: '3', occurences: 2 }],
    atom_data: ['New Osaka Sunrise Soup', 'Miso Soup', 'Bean Curd', 'Miso Soup']
      .map((name) => ({ name })),
  } as CraftingData;
}

test.each(['味噌汤', ' 味增汤 ', 'MISO soup'])('direct result and ingredient: %s', (query) => {
  const book = recipeLookup(menu(), query);
  expect([...book.direct]).toEqual([soup]);
  expect([...book.uses]).toEqual([parent]);
  expect(book.materials).toEqual([{ atom_id: '2', occurences: 1 }]);
});

test('visible producers use exact atom identifiers, never spelling', () => {
  const alternative = { ...soup, ref: 'second' };
  const other = { ...soup, id: 4, ref: 'unrelated' };
  const data = menu([parent, other, soup, alternative]);
  const before = JSON.stringify(data);
  const book = recipeLookup(data, '豆腐');
  expect(book.products.get(2)).toEqual([soup, alternative]);
  expect(book.products.has(3)).toBe(false);
  expect(book.products.get(4)).toEqual([other]);
  expect(book.uses.size).toBe(4);
  expect(JSON.stringify(data)).toBe(before);
  expect(recipeLookup(menu([parent]), '').products.has(2)).toBe(false);
});

test('catalysts, empty lists and craftable-only retain their meaning', () => {
  const reaction = { ...parent, reqs: {}, chem_catalysts: { 2: 1 } };
  const data = menu([reaction, soup]);
  data.display_craftable_only = 1;
  data.craftability = { sun: 1 };
  const book = recipeLookup(data, '味噌');
  expect(book.products.has(2)).toBe(false);
  expect(book.direct.size).toBe(0);
  expect([...book.uses]).toEqual([reaction]);
  expect(usesMaterial(reaction, '2')).toBe(true);
  const empty = menu([]);
  empty.material_occurences = [];
  expect(recipeLookup(empty, 'missing').materials).toEqual([]);
});
