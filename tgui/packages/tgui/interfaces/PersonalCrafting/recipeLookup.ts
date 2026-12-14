import { searchableText } from '../../i18n/search';
import type { CraftingData, Material, Recipe } from './types';

// Match the displayed name as well as the canonical one. The colloquial
// spelling is only a search alias; never use names to connect two recipes.
function normalize(text: string) {
  return text.trim().toLowerCase().replace(/味增/g, '味噌');
}

export function usesMaterial(recipe: Recipe, id: string) {
  return (
    Object.prototype.hasOwnProperty.call(recipe.reqs ?? {}, id) ||
    Object.prototype.hasOwnProperty.call(recipe.chem_catalysts ?? {}, id)
  );
}

export function recipeLookup(data: CraftingData, text: string) {
  const query = normalize(text);
  const matches = (name?: string) =>
    !!name && normalize(searchableText(name)).includes(query);
  const atom = (id: number) => data.atom_data[id - 1]?.name;
  const products = new Map<number, Recipe[]>();
  const materials = new Map<string, Material>();
  for (const item of data.material_occurences) {
    materials.set(item.atom_id, item);
  }
  const direct = new Set<Recipe>();
  const uses = new Set<Recipe>();

  for (const recipe of data.recipes) {
    if (data.display_craftable_only && !data.craftability[recipe.ref]) continue;
    if (recipe.id > 0 && atom(recipe.id)) {
      const alternatives = products.get(recipe.id) ?? [];
      alternatives.push(recipe);
      products.set(recipe.id, alternatives);
    }
    if (!query) continue;
    if (matches(recipe.name) || matches(atom(recipe.id))) direct.add(recipe);
    for (const id of [
      ...Object.keys(recipe.reqs ?? {}),
      ...Object.keys(recipe.chem_catalysts ?? {}),
    ]) {
      if (!matches(atom(Number(id)))) continue;
      uses.add(recipe);
      // DM intentionally omits one-use materials from the default sidebar.
      // Include them only for explicit searches of the visible recipes.
      if (!materials.has(id)) materials.set(id, { atom_id: id, occurences: 1 });
    }
  }
  const ranked = [...materials.values()].sort(
    (a, b) => b.occurences - a.occurences,
  );
  return {
    first: ranked[0]?.atom_id ?? '',
    products,
    query,
    direct,
    uses,
    materials: ranked.filter(
      (item) => !query || matches(atom(Number(item.atom_id))),
    ),
  };
}
