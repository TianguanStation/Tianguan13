import { Button, LabeledList, Section } from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../backend';
import {
  defineMessage,
  type LocalizedMessage,
  translateMessageCurrent,
} from '../i18n';
import { Window } from '../layouts';
import { ColorItem } from './RapidPipeDispenser';

const CRAYON_CATEGORY_MESSAGES: Record<string, LocalizedMessage> = {
  Graffiti: defineMessage('crayon.category', 'Graffiti'),
  'Graffiti Large Horizontal': defineMessage(
    'crayon.category',
    'Graffiti Large Horizontal',
  ),
  Symbols: defineMessage('crayon.category', 'Symbols'),
  Drawings: defineMessage('crayon.category', 'Drawings'),
  Oriented: defineMessage('crayon.category', 'Oriented'),
  Runes: defineMessage('crayon.category', 'Runes'),
  Random: defineMessage('crayon.category', 'Random'),
};

const CRAYON_STENCIL_MESSAGES: Record<string, LocalizedMessage> = {
  // Graffiti
  amyjon: defineMessage('crayon.stencil', 'amyjon'),
  antilizard: defineMessage('crayon.stencil', 'antilizard'),
  body: defineMessage('crayon.stencil', 'body'),
  cyka: defineMessage('crayon.stencil', 'cyka'),
  dwarf: defineMessage('crayon.stencil', 'dwarf'),
  end: defineMessage('crayon.stencil', 'end'),
  engie: defineMessage('crayon.stencil', 'engie'),
  face: defineMessage('crayon.stencil', 'face'),
  guy: defineMessage('crayon.stencil', 'guy'),
  matt: defineMessage('crayon.stencil', 'matt'),
  prolizard: defineMessage('crayon.stencil', 'prolizard'),
  revolution: defineMessage('crayon.stencil', 'revolution'),
  star: defineMessage('crayon.stencil', 'star'),
  uboa: defineMessage('crayon.stencil', 'uboa'),
  // Graffiti Large Horizontal
  furrypride: defineMessage('crayon.stencil', 'furrypride'),
  paint: defineMessage('crayon.stencil', 'paint'),
  secborg: defineMessage('crayon.stencil', 'secborg'),
  yiffhell: defineMessage('crayon.stencil', 'yiffhell'),
  // Symbols
  biohazard: defineMessage('crayon.stencil', 'biohazard'),
  credit: defineMessage('crayon.stencil', 'credit'),
  danger: defineMessage('crayon.stencil', 'danger'),
  electricdanger: defineMessage('crayon.stencil', 'electricdanger'),
  firedanger: defineMessage('crayon.stencil', 'firedanger'),
  evac: defineMessage('crayon.stencil', 'evac'),
  food: defineMessage('crayon.stencil', 'food'),
  heart: defineMessage('crayon.stencil', 'heart'),
  like: defineMessage('crayon.stencil', 'like'),
  med: defineMessage('crayon.stencil', 'med'),
  nay: defineMessage('crayon.stencil', 'nay'),
  peace: defineMessage('crayon.stencil', 'peace'),
  radiation: defineMessage('crayon.stencil', 'radiation'),
  safe: defineMessage('crayon.stencil', 'safe'),
  shop: defineMessage('crayon.stencil', 'shop'),
  skull: defineMessage('crayon.stencil', 'skull'),
  space: defineMessage('crayon.stencil', 'space'),
  trade: defineMessage('crayon.stencil', 'trade'),
  scp: defineMessage('crayon.stencil', 'scp'),
  // Drawings
  beepsky: defineMessage('crayon.stencil', 'beepsky'),
  blueprint: defineMessage('crayon.stencil', 'blueprint'),
  bottle: defineMessage('crayon.stencil', 'bottle'),
  brush: defineMessage('crayon.stencil', 'brush'),
  carp: defineMessage('crayon.stencil', 'carp'),
  cat: defineMessage('crayon.stencil', 'cat'),
  clown: defineMessage('crayon.stencil', 'clown'),
  corgi: defineMessage('crayon.stencil', 'corgi'),
  disk: defineMessage('crayon.stencil', 'disk'),
  fireaxe: defineMessage('crayon.stencil', 'fireaxe'),
  ghost: defineMessage('crayon.stencil', 'ghost'),
  largebrush: defineMessage('crayon.stencil', 'largebrush'),
  scroll: defineMessage('crayon.stencil', 'scroll'),
  shotgun: defineMessage('crayon.stencil', 'shotgun'),
  smallbrush: defineMessage('crayon.stencil', 'smallbrush'),
  snake: defineMessage('crayon.stencil', 'snake'),
  splatter: defineMessage('crayon.stencil', 'splatter'),
  stickman: defineMessage('crayon.stencil', 'stickman'),
  taser: defineMessage('crayon.stencil', 'taser'),
  toilet: defineMessage('crayon.stencil', 'toilet'),
  toolbox: defineMessage('crayon.stencil', 'toolbox'),
  bdragon: defineMessage('crayon.stencil', 'bdragon'),
  booty: defineMessage('crayon.stencil', 'booty'),
  boobs: defineMessage('crayon.stencil', 'boobs'),
  // Oriented
  arrow: defineMessage('crayon.stencil', 'arrow'),
  chevron: defineMessage('crayon.stencil', 'chevron'),
  clawprint: defineMessage('crayon.stencil', 'clawprint'),
  footprint: defineMessage('crayon.stencil', 'footprint'),
  line: defineMessage('crayon.stencil', 'line'),
  pawprint: defineMessage('crayon.stencil', 'pawprint'),
  shortline: defineMessage('crayon.stencil', 'shortline'),
  thinline: defineMessage('crayon.stencil', 'thinline'),
  // Runes
  rune1: defineMessage('crayon.stencil', 'rune1'),
  rune2: defineMessage('crayon.stencil', 'rune2'),
  rune3: defineMessage('crayon.stencil', 'rune3'),
  rune4: defineMessage('crayon.stencil', 'rune4'),
  rune5: defineMessage('crayon.stencil', 'rune5'),
  rune6: defineMessage('crayon.stencil', 'rune6'),
  // Random
  'Random Anything': defineMessage('crayon.stencil', 'Random Anything'),
  'Random Drawing': defineMessage('crayon.stencil', 'Random Drawing'),
  'Random Graffiti': defineMessage('crayon.stencil', 'Random Graffiti'),
  'Random Oriented': defineMessage('crayon.stencil', 'Random Oriented'),
  'Random Letter': defineMessage('crayon.stencil', 'Random Letter'),
  'Random Number': defineMessage('crayon.stencil', 'Random Number'),
  'Random Punctuation': defineMessage('crayon.stencil', 'Random Punctuation'),
  'Random Rune': defineMessage('crayon.stencil', 'Random Rune'),
  'Random Symbol': defineMessage('crayon.stencil', 'Random Symbol'),
};

const translateCrayonCategory = (name: string) => {
  const message = CRAYON_CATEGORY_MESSAGES[name];
  return message ? translateMessageCurrent(message) : name;
};

const translateCrayonStencil = (item: string) => {
  const message = CRAYON_STENCIL_MESSAGES[item];
  return message ? translateMessageCurrent(message) : item;
};

type Data = {
  has_cap: BooleanLike;
  can_change_colour: BooleanLike;
  drawables: Drawable[];
  is_capped: BooleanLike;
  selected_stencil: string;
  is_literate_user: BooleanLike;
  text_buffer: string;
};

type Drawable = {
  items: { item: string }[];
  name: string;
};

export const Crayon = (props) => {
  const { act, data } = useBackend<Data>();
  const {
    has_cap,
    can_change_colour,
    drawables = [],
    is_capped,
    selected_stencil,
    is_literate_user,
    text_buffer,
    washable_coloring_mode,
    remove_coloring,
  } = data;
  const capOrChanges = has_cap || can_change_colour;

  return (
    <Window width={600} height={600}>
      <Window.Content scrollable>
        {!!capOrChanges && (
          <Section title="Basic">
            <LabeledList>
              <LabeledList.Item label="Cap">
                <Button
                  icon={is_capped ? 'power-off' : 'times'}
                  content={is_capped ? 'On' : 'Off'}
                  selected={is_capped}
                  onClick={() => act('toggle_cap')}
                />
              </LabeledList.Item>
              <ColorItem />
              <LabeledList.Item>
                <Button
                  content="Custom color"
                  onClick={() => act('custom_color')}
                />
              </LabeledList.Item>
              <LabeledList.Item>
                <Button
                  content={washable_coloring_mode ? 'Washable paint' : 'Permanent paint'}
                  onClick={() => act('change_color_mode')}
                />
                <Button
                  content={remove_coloring ? 'Remove paint mode' : 'Paint mode'}
                  selected={remove_coloring}
                  onClick={() => act('toggle_remove_coloring')}
                />
              </LabeledList.Item>
            </LabeledList>
          </Section>
        )}
        <Section title="Stencil">
          <LabeledList>
            {drawables.map((drawable) => {
              const items = drawable.items || [];
              return (
                <LabeledList.Item
                  key={drawable.name}
                  label={translateCrayonCategory(drawable.name)}
                >
                  {items.map((item) => (
                    <Button
                      key={item.item}
                      content={translateCrayonStencil(item.item)}
                      selected={item.item === selected_stencil}
                      onClick={() =>
                        act('select_stencil', {
                          item: item.item,
                        })
                      }
                    />
                  ))}
                </LabeledList.Item>
              );
            })}
          </LabeledList>
        </Section>
        {!!is_literate_user && (
          <Section title="Text">
            <LabeledList>
              <LabeledList.Item label="Current Buffer">
                {text_buffer}
              </LabeledList.Item>
            </LabeledList>
            <Button content="New Text" onClick={() => act('enter_text')} />
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
