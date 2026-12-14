import { type ReactNode, useLayoutEffect, useRef, useState } from 'react';
import { useBackend } from 'tgui/backend';
import { translateCurrent } from '../../../i18n/catalog';
import { displayTextOf } from '../../../i18n/localize';
import type { CraftingData, Recipe } from '../types';
import { RecipeLinks } from './Ingredient';
import { RecipeContent } from './RecipeContent';

// One modal, one level at a time. Only IDs from the current visible list
// may be followed. A cycle ends at an ordinary, non-clickable ingredient.
export function RecipeGuide(props: {
  products: Map<number, Recipe[]>;
  children: ReactNode;
}) {
  const { data } = useBackend<CraftingData>();
  const [trail, setTrail] = useState<number[]>([]);
  const dialog = useRef<HTMLDialogElement>(null);
  const back = useRef<HTMLButtonElement>(null);
  const available = (id: number) =>
    props.products.has(id) && !trail.includes(id);
  const active =
    trail.length > 0 && trail.every((id) => props.products.has(id));
  const current = trail[trail.length - 1];
  const open = (id: number) => {
    if (available(id)) setTrail([...trail, id]);
  };
  const pop = () => setTrail(trail.slice(0, -1));
  useLayoutEffect(() => {
    const panel = dialog.current!;
    if (!active) {
      if (panel.open) panel.close();
      if (trail.length) setTrail([]);
      return;
    }
    if (!panel.open) panel.showModal();
    panel.scrollTop = 0;
    back.current?.focus();
  }, [active, trail]);

  return (
    <>
      {/* Keep the source link mounted while the modal owns keyboard focus. */}
      <RecipeLinks.Provider value={{ available: (id) => props.products.has(id), open }}>
        {props.children}
      </RecipeLinks.Provider>
      <dialog
        ref={dialog}
        className="RecipeGuide"
        aria-label={translateCurrent('Recipes')}
        onCancel={(event) => {
          event.preventDefault();
          pop();
        }}
        onKeyDown={(event) => event.stopPropagation()}
        onKeyUp={(event) => event.stopPropagation()}
      >
        <header>
          <button ref={back} type="button" onClick={pop}>
            {translateCurrent('Back')}
          </button>
          <strong aria-live="polite">
            {translateCurrent('Recipes')} ·{' '}
            {active && displayTextOf(data.atom_data[current - 1].name)}
          </strong>
          <button type="button" onClick={() => setTrail([])}>
            {translateCurrent('Close')}
          </button>
        </header>
        <RecipeLinks.Provider value={{ available, open }}>
          {active &&
            props.products.get(current)?.map((recipe) => (
              <RecipeContent
                key={recipe.ref}
                item={recipe}
                mode={data.mode}
                diet={data.diet}
                busy={data.busy}
                craftable={false}
                readOnly
              />
            ))}
        </RecipeLinks.Provider>
      </dialog>
    </>
  );
}
