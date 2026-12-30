import {
  AnimatedNumber,
  Box,
  Button,
  LabeledList,
  Section,
} from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import {
  defineMessage,
  translateCurrent,
  translateMessageCurrent,
} from '../i18n';
import { Window } from '../layouts';

const formatCargoHoldReport = (report: string | undefined) => {
  if (!report) {
    return report;
  }
  if (report.startsWith('Predicted value: ')) {
    const rest = report.slice('Predicted value: '.length);
    return translateMessageCurrent(
      defineMessage('cargo-hold.predicted-value', 'Predicted value: {0}'),
      [rest],
    );
  }
  if (report.startsWith('Sold: ')) {
    const rest = report.slice('Sold: '.length);
    return translateMessageCurrent(
      defineMessage('cargo-hold.sold', 'Sold: {0}'),
      [rest === 'Nothing' ? translateCurrent('Nothing') : rest],
    );
  }
  return report;
};

type Data = {
  points: number;
  pad: string;
  sending: BooleanLike;
  status_report: string;
};

export const CargoHoldTerminal = (props) => {
  const { act, data } = useBackend<Data>();
  const { points, pad, sending, status_report } = data;

  return (
    <Window width={600} height={230}>
      <Window.Content scrollable>
        <Section>
          <LabeledList>
            <LabeledList.Item label="Current Cargo Value">
              <Box inline bold>
                <AnimatedNumber value={Math.round(points)} /> credits
              </Box>
            </LabeledList.Item>
          </LabeledList>
        </Section>
        <Section
          title="Cargo Pad"
          buttons={
            <>
              <Button
                icon={'sync'}
                content={'Recalculate Value'}
                disabled={!pad}
                onClick={() => act('recalc')}
              />
              <Button
                icon={sending ? 'times' : 'arrow-up'}
                content={sending ? 'Stop Sending' : 'Send Goods'}
                selected={sending}
                disabled={!pad}
                onClick={() => act(sending ? 'stop' : 'send')}
              />
            </>
          }
        >
          <LabeledList>
            <LabeledList.Item label="Status" color={pad ? 'good' : 'bad'}>
              {pad ? 'Online' : 'Not Found'}
            </LabeledList.Item>
            <LabeledList.Item label="Cargo Report">
              {formatCargoHoldReport(status_report)}
            </LabeledList.Item>
          </LabeledList>
        </Section>
      </Window.Content>
    </Window>
  );
};
