import { searchableText } from '../../i18n/search';
import type { Supply, SupplyCategory } from './types';

export type CatalogSupply = Supply & { searchGroup?: string };

/** Only search packs and contents already sent to this console. Page in the view. */
export function searchForSupplies(
  supplies: SupplyCategory[],
  search: string,
): CatalogSupply[] {
  const query = search.trim().toLowerCase();
  if (!query) return [];

  const matches = (value: unknown) => searchableText(value).includes(query);
  return supplies.flatMap(({ name, packs }) => {
    const found = matches(name)
      ? packs
      : packs.filter(
          (pack) =>
            matches(pack.name) ||
            matches(pack.subcategory) ||
            matches(pack.desc) ||
            pack.contains?.some((item) => matches(item.name)),
        );
    return found.map((pack) => ({ ...pack, searchGroup: name }));
  });
}
