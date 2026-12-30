
import {
  Box,
  Button,
  Flex,
  LabeledList,
  NoticeBox,
  ProgressBar,
  Section,
  Stack,
  Tabs,
  Tooltip
} from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';

import { useState } from 'react';
import { useBackend } from '../backend';
import { defineMessage, translateMessageCurrent } from '../i18n';
import { localizeHtml } from '../i18n'; // ZH EDIT - I18N
import { Window } from '../layouts';


// Main window content.

type Data = {
  pad: string;
  sending: BooleanLike;
  status_report: string;
  picking: BooleanLike;

  id_inserted: BooleanLike;
  id_bounty_info: string;
  id_bounty_value: number;
  id_bounty_num: number;

  id_bounty_names: string[];
  id_bounty_infos: string[];
  id_bounty_values: number[];

  listBounty: singleBounty[];
  claimed_bounties: number;
};

type singleBounty = {
  name: string;
  description: string;
  reward: number;
  shipped: number;
  claimed: BooleanLike;
  maximum: number;
  priority: BooleanLike;
  unique: BooleanLike;
}


export const CivCargoHoldTerminal = (props) => {
  const { act, data } = useBackend<Data>();
  const { id_inserted } = data;

  const in_text = 'Welcome valued employee.';
  const out_text = 'To begin, insert your ID into the console.';
  const [tab, setTab] = useState('personal');
  const listBounties = data.listBounty || [];

  return (
    <Window width={580} height={375}>
      <Window.Content scrollable>
        <Flex>
          <Flex.Item grow>
            <Section>

              <Tabs fluid>
                <Tabs.Tab
                  icon="user"
                  onClick={() => setTab('personal')}
                  selected={tab === 'personal'}
                  backgroundColor={tab === 'personal' ? "green" : "default"}
                >
                  Personal Bounties
                </Tabs.Tab>
                <Tabs.Tab
                  icon="space-shuttle"
                  onClick={() => setTab('station')}
                  selected={tab === 'station'}
                  backgroundColor={tab === 'station' ? "brown" : "default"}
                >
                  Station Bounties
                </Tabs.Tab>
              </Tabs>
            </Section>

            <NoticeBox color={!id_inserted ? 'default' : 'blue'}>
              {id_inserted ? in_text : out_text}
            </NoticeBox>

            {tab === 'personal' ?
              <PersonalBountyBlock />
            :
              <GlobalBountyBlock />
            }
          </Flex.Item>
        </Flex>
      </Window.Content>
    </Window>
  );
};

const formatBountyStatusReport = (report: string | undefined) => {
  if (!report) {
    return report;
  }
  const trimmed = report.trim();
  const bountyMatch = trimmed.match(
    /^Bounty Targets? Found x(\d+)\.(?:\s+x(\d+) Bount(?:y|ies) completed! Please give your bounty cubes? to cargo for your automated payout shortly\.)?$/,
  );
  if (bountyMatch) {
    const [, found, completed] = bountyMatch;
    if (completed) {
      return translateMessageCurrent(
        defineMessage(
          'civilian-cargo.bounty-target-completed',
          'Bounty Target Found x{0}. x{1} Bounty completed! Please give your bounty cube to cargo for your automated payout shortly.',
        ),
        [found, completed],
      );
    }
    return translateMessageCurrent(
      defineMessage(
        'civilian-cargo.bounty-target-found',
        'Bounty Target Found x{0}.',
      ),
      [found],
    );
  }
  return report;
};

// Block for the personal bounty information.
const PersonalBountyBlock = (props) => {
  const { act, data } = useBackend<Data>();
  const { pad, sending, status_report, id_inserted, id_bounty_info, picking } = data;
  return (
    <>
      <Section
        title="Cargo Pad"
        buttons={
          <>
            <Button
              icon={'sync'}
              tooltip={'Check Contents'}
              disabled={!pad || !id_inserted}
              onClick={() => act('recalc')} />
            <Button
              icon={sending ? 'times' : 'arrow-up'}
              tooltip={sending ? 'Stop Sending' : 'Send Goods'}
              selected={sending}
              disabled={!pad || !id_inserted}
              onClick={() => act(sending ? 'stop' : 'send')} />
            <Button
              icon={id_bounty_info ? 'recycle' : 'pen'}
              color={id_bounty_info ? 'green' : 'default'}
              tooltip={id_bounty_info ? 'Replace Bounty' : 'New Bounty'}
              disabled={!id_inserted}
              onClick={() => act('bounty')} />
            <Button
              icon={'download'}
              content={'Eject ID'}
              disabled={!id_inserted}
              onClick={() => act('eject')} />
          </>}
        >
        <LabeledList>
          <LabeledList.Item label="Status" color={pad ? 'good' : 'bad'}>
            {pad ? 'Online' : 'Not Found'}
          </LabeledList.Item>
          <LabeledList.Item label="Cargo Report">
            {formatBountyStatusReport(status_report)}
          </LabeledList.Item>
        </LabeledList>
      </Section>
      {picking ? <BountyPickBox /> : <BountyTextBox />}
    </>
  );
};


const BountyTextBox = (props) => {
  const { data } = useBackend<Data>();
  const { id_bounty_info, id_bounty_value, id_bounty_num } = data;
  const na_text = 'N/A, please add a new bounty.';
  return (
    <Section title="Bounty Info">
      <LabeledList>
        <LabeledList.Item label="Description">
          {id_bounty_info ? id_bounty_info : na_text}
        </LabeledList.Item>
        <LabeledList.Item label="Quantity">
          {id_bounty_info ? id_bounty_num : 'N/A'}
        </LabeledList.Item>
        <LabeledList.Item label="Value">
          {id_bounty_info ? id_bounty_value : 'N/A'}
        </LabeledList.Item>
      </LabeledList>
    </Section>
  );
};


const BountyPickBox = (props) => {
  const { act, data } = useBackend<Data>();
  const { id_bounty_names, id_bounty_infos, id_bounty_values } = data;
  return (
    <Section title="Please Select a Bounty:" textAlign="center">
      <Flex width="100%" wrap>
        <Flex.Item shrink={0} grow={0.5}>
          <BountyPickButton
            bounty_name={id_bounty_names[0]}
            bounty_info={id_bounty_infos[0]}
            bounty_value={id_bounty_values[0]}
            pick_value={1}
            act={act}
          />
        </Flex.Item>
        <Flex.Item shrink={0} grow={0.5} px={1}>
          <BountyPickButton
            bounty_name={id_bounty_names[1]}
            bounty_info={id_bounty_infos[1]}
            bounty_value={id_bounty_values[1]}
            pick_value={2}
            act={act}
          />
        </Flex.Item>
        <Flex.Item shrink={0} grow={0.5}>
          <BountyPickButton
            bounty_name={id_bounty_names[2]}
            bounty_info={id_bounty_infos[2]}
            bounty_value={id_bounty_values[2]}
            pick_value={3}
            act={act}
          />
        </Flex.Item>
      </Flex>
    </Section>
  );
};

const BountyPickButton = (props) => {
  return (
    <Button
      fluid
      color="green"
      onClick={() => props.act('pick', { value: props.pick_value })}
      style={{
        display: 'flex',
        textWrap: 'wrap',
        whiteSpace: 'normal',
        paddingLeft: '0',
        paddingRight: '0',
      }}
    >
      <Box>{props.bounty_name}</Box>
      <Box
        textAlign="left"
        color="black"
        backgroundColor="linen"
        lineHeight="1.2em"
        p={1}
      >
        {/* ZH EDIT CHANGE - I18N overlay HTML. ORIGINAL: dangerouslySetInnerHTML={{ __html: props.bounty_info }} */}
        <Box
          dangerouslySetInnerHTML={{ __html: localizeHtml(props.bounty_info) }}
        />
      </Box>
      <Box>
        {translateMessageCurrent(
          defineMessage('civilian-cargo.payout', 'Payout: {0} cr'),
          [props.bounty_value ?? ''],
        )}
      </Box>
    </Button>
  );
};

const GlobalBountyBlock = (props) => {
  const { act, data } = useBackend<Data>();
  const {
    listBounty = [],
    sending,
    pad,
    id_inserted,
  } = data;

  const [localBounty, setBountyData] = useState<singleBounty>({
    name: 'n/a',
    description: '',
    reward: 0,
    shipped: 0,
    claimed: false,
    maximum: 0,
    priority: false,
    unique: false,
  });

  const [bountyTab, setBountyTab] = useState(0);

  const safeListBounty = Array.isArray(listBounty) ? listBounty : [];
  return (
    <Stack fill scrollable>
      <Stack.Item
        width="30%"
        >
        <Tabs
          vertical
          fluid
        >
          {safeListBounty.length < 1 ? (
            <Tabs.Tab
            onClick={() => { act('update_list'); setBountyTab(0); }}
            backgroundColor="blue"
            textColor="white"
            width="100%"
            bold
            icon="refresh"
          >
            Update List
          </Tabs.Tab>
          ) : (
            <Tabs.Tab
              textColor="#ffffffe5"
              align="center"
              >
              <Tooltip content="The total number of global bounties will go up by 1 for every 3 completed!">
                <Box className="Marquee">
                  {translateMessageCurrent(
                    data.claimed_bounties === 0
                      ? defineMessage(
                          'civilian-cargo.bounties-served-none',
                          '{0} bounties served.',
                        )
                      : data.claimed_bounties === 1
                        ? defineMessage(
                            'civilian-cargo.bounty-served',
                            '{0} bounty served!',
                          )
                        : defineMessage(
                            'civilian-cargo.bounties-served',
                            '{0} bounties served!',
                          ),
                    [data.claimed_bounties],
                  )}
                </Box>
              </Tooltip>
            </Tabs.Tab>
          )}

          <Tabs.Tab
            mt={0.5}
            onClick={() => act('print')}
            backgroundColor="#ffffff70"
            textColor="white"
            width="100%"
            bold
            icon="print"
          >
            Printout List
          </Tabs.Tab>
          {safeListBounty.map((bounty) => (
            <Tabs.Tab
              key={bounty.name}
              pt={0.75}
              pb={0.75}
              mt={0.5}
              width="100%"
              backgroundColor={bounty.priority ? "#cec328a8" : (bounty.unique ? "#00fff270" : "#d1d1d170")}
              textColor="white"
              onClick={() => { setBountyData(bounty); setBountyTab(safeListBounty.indexOf(bounty)); }}
              className="Tab_Flash"
              bold={bountyTab === safeListBounty.indexOf(bounty)}
              icon={bounty.priority ? 'star' : (bounty.unique ? 'gem' : '')}
              selected={bountyTab === safeListBounty.indexOf(bounty)}
            >
              {bounty.name}
            </Tabs.Tab>
          ))}
        </Tabs>
      </Stack.Item>
      <Stack.Item grow>
        {localBounty.reward !== 0 ? (
          <Section
            title={localBounty.name}
            style={{
              textWrap: 'wrap',
              whiteSpace: 'normal',
              paddingLeft: '0',
              paddingRight: '0',
            }}
            >
          <ProgressBar
            value={localBounty.shipped}
            maxValue={localBounty.maximum}
            p={1}
            >
          {localBounty.shipped} / {localBounty.maximum} shipped.
          </ProgressBar>
              <Box
                // ZH EDIT CHANGE - I18N overlay HTML. ORIGINAL: dangerouslySetInnerHTML={{__html:localBounty.description }}
                dangerouslySetInnerHTML={{ __html: localizeHtml(localBounty.description) }}
                p={1}
              />
              <br />
              <Box
                py={1.25}
                pl={2}
                my={0.75}
                style={{
                  borderRadius: '5px',
                  textDecoration: 'underline dotted',
                  textDecorationColor: '#ffffff8e',
                  textDecorationThickness: '2px',
                }}
                backgroundColor="green"
                color="white"
              >
                <Tooltip content={`You'll receive a cut of ${Math.round(localBounty.reward * 0.3)} Credits.`}>
                  <b>Reward:</b> {localBounty.reward} Credits
                </Tooltip>
            </Box>
          <Button
            width="100%"
            icon={sending ? 'times' : 'arrow-up'}
            tooltip={sending ? 'Stop Sending' : 'Send Goods'}
            selected={sending}
            disabled={!pad || !id_inserted}
            onClick={() => { act(sending ? 'stop' : 'send', { global: true}); setBountyTab(0); }}
          >
            Send & Claim
          </Button>
        </Section>
        ) : (
          <NoticeBox
            width="100%">
            Please select a bounty from the list.
          </NoticeBox>
        )}
      </Stack.Item>
    </Stack>
  )
}
