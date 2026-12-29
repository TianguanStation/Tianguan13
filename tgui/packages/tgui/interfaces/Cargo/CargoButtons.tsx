import { Box, Button } from 'tgui-core/components';
import { formatMoney } from 'tgui-core/format';

import { useBackend } from '../../backend';
import { defineMessage, translateMessageCurrent } from '../../i18n';
import type { CargoData } from './types';

export function CargoCartButtons(props) {
  const { act, data } = useBackend<CargoData>();
  const { cart = [], requestonly, can_send, can_approve_requests, displayed_currency_name } = data;

  let total = 0;
  let amount = 0;
  for (let i = 0; i < cart.length; i++) {
    amount += cart[i].amount;
    total += cart[i].cost;
  }

  const canClear =
    !requestonly && !!can_send && !!can_approve_requests && cart.length > 0;

  return (
    <>
      <Box inline mx={1}>
        <span>
          {amount === 0
            ? 'Cart is empty'
            : amount === 1
              ? '1 item'
              : translateMessageCurrent(
                  defineMessage('cargo.cart-items', '{0} items'),
                  [amount],
                )}
        </span>
        {total > 0 && (
          <span>{` (${formatMoney(total)}${displayed_currency_name})`}</span>
        )}
      </Box>

      <Button
        disabled={!canClear}
        icon="times"
        color="transparent"
        onClick={() => act('clear')}
      >
        Clear
      </Button>
    </>
  );
}
