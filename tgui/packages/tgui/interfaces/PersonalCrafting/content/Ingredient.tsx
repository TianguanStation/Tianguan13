import { createContext, type ReactNode, useContext } from 'react';
import { translateCurrent } from '../../../i18n/catalog';

export const RecipeLinks = createContext<{
  available: (id: number) => boolean;
  open: (id: number) => void;
} | null>(null);

export function Ingredient(props: { id: number; children: ReactNode }) {
  const links = useContext(RecipeLinks);
  if (!links?.available(props.id)) return <>{props.children}</>;
  const label = translateCurrent('Recipes');
  return (
    <button
      type="button"
      className="RecipeLink"
      aria-haspopup="dialog"
      title={label}
      onKeyDown={(event) => {
        if (event.key === 'Enter' || event.key === ' ') event.stopPropagation();
      }}
      onClick={() => links.open(props.id)}
    >
      {props.children}
      <span aria-hidden="true"> ↗</span>
    </button>
  );
}
