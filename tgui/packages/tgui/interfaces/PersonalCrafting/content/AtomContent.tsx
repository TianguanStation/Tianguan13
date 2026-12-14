import { useBackend } from 'tgui/backend';
import { Box } from 'tgui-core/components';

import { displayTextOf } from '../../../i18n/localize';
import { findIcon } from '../helpers';
import type { CraftingData } from '../types';
import { Ingredient } from './Ingredient';

type Props = {
  amount: number;
  ingredient?: boolean;
  atom_id: string;
};

export function AtomContent(props: Props) {
  const { amount } = props;
  const { data } = useBackend<CraftingData>();

  const atom_id = Number(props.atom_id);
  const atom = data.atom_data[atom_id - 1];

  const label = (
    <>
      {displayTextOf(atom.name)}
      {atom.is_reagent ? `\xa0${amount}u` : amount > 1 && `\xa0${amount}x`}
    </>
  );

  return (
    <Box my={1}>
      <Box
        verticalAlign="middle"
        inline
        my={-1}
        mr={0.5}
        className={findIcon(atom_id, data)}
      />
      <Box inline verticalAlign="middle">
        {props.ingredient ? <Ingredient id={atom_id}>{label}</Ingredient> : label}
      </Box>
    </Box>
  );
}
