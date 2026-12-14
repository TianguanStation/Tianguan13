import { useBackend } from 'tgui/backend';
import {
  Box,
  Button,
  Divider,
  Icon,
  Section,
  Stack,
  Tooltip,
} from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';

import { displayTextOf } from '../../../i18n/localize';
import { GroupTitle } from '../GroupTitle';
import { findIcon } from '../helpers';
import { type CraftingData, type Diet, MODE, type Recipe } from '../types';
import { AtomContent } from './AtomContent';
import { FoodtypeContent } from './FoodtypeContent';
import { Ingredient } from './Ingredient';
import { ToolContent } from './ToolContent';

type Props = {
  busy: BooleanLike;
  craftable: boolean;
  item: Recipe;
  mode: BooleanLike;
};

export function RecipeContentCompact(props: Props) {
  const { item, craftable, busy, mode } = props;
  const { act, data } = useBackend<CraftingData>();

  return (
    <Section>
      <Stack my={-0.75}>
        <Stack.Item>
          <Box className={findIcon(item.id, data)} />
        </Stack.Item>
        <Stack.Item grow className="RecipeBody">
          <Stack className="RecipeColumns">
            <Stack.Item grow>
              <Box mb={0.5} bold style={{ textTransform: 'capitalize' }}>
                {item.name}
              </Box>
              <Box style={{ textTransform: 'capitalize' }} color="gray">
                {[
                  ...Object.entries(item.reqs ?? {}),
                  ...Object.entries(item.chem_catalysts ?? {}),
                ].map(([id, amount], i) => {
                  const atom = data.atom_data[Number(id) - 1];
                  if (!atom) return null;
                  return (
                    <span key={i}>
                      {i > 0 && ', '}
                      <Ingredient id={Number(id)}>
                        {displayTextOf(atom.name)}
                        {atom.is_reagent
                          ? `\xa0${amount}u`
                          : amount > 1 && `\xa0${amount}x`}
                      </Ingredient>
                    </span>
                  );
                })}

                {item.tool_paths &&
                  ', ' +
                    item.tool_paths
                      .map((item) => data.atom_data[Number(item) - 1]?.name)
                      .join(', ')}
                {item.machinery &&
                  ', ' +
                    item.machinery
                      .map((item) => data.atom_data[Number(item) - 1]?.name)
                      .join(', ')}
                {item.structures &&
                  ', ' +
                    item.structures
                      .map((item) => data.atom_data[Number(item) - 1]?.name)
                      .join(', ')}
              </Box>
            </Stack.Item>
            <Stack.Item>
              {!item.non_craftable ? (
                <Box>
                  {!!item.tool_behaviors && (
                    <Tooltip
                      content={`Tools: ${item.tool_behaviors.join(', ')}`}
                    >
                      <Icon p={1} name="screwdriver-wrench" />
                    </Tooltip>
                  )}
                  <Button
                    my={0.3}
                    lineHeight={2.5}
                    align="center"
                    disabled={!craftable || busy}
                    icon={
                      busy
                        ? 'circle-notch'
                        : mode === MODE.cooking
                          ? 'utensils'
                          : 'hammer'
                    }
                    iconSpin={!!busy}
                    onClick={() =>
                      act('make', {
                        recipe: item.ref,
                      })
                    }
                  >
                    Make
                  </Button>
                  {!!item.mass_craftable && (
                    <Button
                      my={0.3}
                      lineHeight={2.5}
                      width="32px"
                      align="center"
                      tooltip="Repeat this craft until you run out of ingredients."
                      tooltipPosition="top"
                      disabled={!craftable || busy}
                      icon="repeat"
                      iconSpin={!!busy}
                      onClick={() =>
                        act('make_mass', {
                          recipe: item.ref,
                        })
                      }
                    />
                  )}
                </Box>
              ) : (
                item.steps && (
                  <Tooltip
                    content={item.steps.map((step) => (
                      <Box key={step}>{step}</Box>
                    ))}
                  >
                    <Box fontSize={1.5} p={1}>
                      <Icon name="circle-question-o" />
                    </Box>
                  </Tooltip>
                )
              )}
            </Stack.Item>
          </Stack>
        </Stack.Item>
      </Stack>
    </Section>
  );
}

type FullProps = Props & {
  readOnly?: boolean;
  diet: Diet;
};

export function RecipeContent(props: FullProps) {
  const { item, craftable, busy, mode, diet } = props;
  const { act, data } = useBackend<CraftingData>();

  return (
    <Section>
      <Stack>
        <Stack.Item className="RecipePreview">
          <Box textAlign="center" minWidth="64px" minHeight="64px" mr={1}>
            <Box
              style={{
                transform: 'scale(1.5)',
              }}
              m="16px"
              className={findIcon(item.id, data)}
            />
          </Box>
        </Stack.Item>
        <Stack.Item grow className="RecipeBody">
          <Stack className="RecipeColumns">
            <Stack.Item grow={5}>
              <Box mb={1} bold style={{ textTransform: 'capitalize' }}>
                {item.name}
              </Box>
              {item.desc && <Box color="gray">{item.desc}</Box>}
              {!!item.has_food_effect && (
                <Box my={2} color="pink">
                  <Icon name="wand-magic-sparkles" mr={1} />
                  Special effect on consumption.
                </Box>
              )}
              <Box style={{ textTransform: 'capitalize' }}>
                {item.reqs && (
                  <Box>
                    <GroupTitle
                      title={
                        mode === MODE.cooking ? 'Ingredients' : 'Materials'
                      }
                    />
                    {Object.keys(item.reqs).map((atom_id) => (
                      <AtomContent
                        ingredient
                        key={atom_id}
                        atom_id={atom_id}
                        amount={item.reqs[atom_id]}
                      />
                    ))}
                  </Box>
                )}
                {item.chem_catalysts && (
                  <Box>
                    <GroupTitle title="Catalysts" />
                    {Object.keys(item.chem_catalysts).map((atom_id) => (
                      <AtomContent
                        ingredient
                        key={atom_id}
                        atom_id={atom_id}
                        amount={item.chem_catalysts[atom_id]}
                      />
                    ))}
                  </Box>
                )}
                {(item.tool_paths || item.tool_behaviors) && (
                  <Box>
                    <GroupTitle title="Tools" />
                    {item.tool_paths?.map((tool) => (
                      <AtomContent key={tool} atom_id={tool} amount={1} />
                    ))}
                    {item.tool_behaviors?.map((tool) => (
                      <ToolContent key={tool} tool={tool} />
                    ))}
                  </Box>
                )}
                {item.machinery && (
                  <Box>
                    <GroupTitle title="Machinery" />
                    {item.machinery.map((atom_id) => (
                      <AtomContent key={atom_id} atom_id={atom_id} amount={1} />
                    ))}
                  </Box>
                )}
                {item.structures && (
                  <Box>
                    <GroupTitle title="Structures" />
                    {item.structures.map((atom_id) => (
                      <AtomContent key={atom_id} atom_id={atom_id} amount={1} />
                    ))}
                  </Box>
                )}
              </Box>
              {!!item.steps?.length && (
                <Box>
                  <GroupTitle title="Steps" />
                  <ul style={{ paddingLeft: '20px' }}>
                    {item.steps.map((step) => (
                      <li key={step}>{step}</li>
                    ))}
                  </ul>
                </Box>
              )}
            </Stack.Item>
            <Stack.Item pl={1} grow={2}>
              <Stack vertical>
                <Stack.Item>
                  {!props.readOnly && !item.non_craftable && (
                    <Stack>
                      <Stack.Item grow>
                        <Button
                          lineHeight={2.5}
                          align="center"
                          fluid
                          disabled={!craftable || busy}
                          icon={
                            busy
                              ? 'circle-notch'
                              : mode === MODE.cooking
                                ? 'utensils'
                                : 'hammer'
                          }
                          iconSpin={!!busy}
                          onClick={() =>
                            act('make', {
                              recipe: item.ref,
                            })
                          }
                        >
                          Make
                        </Button>
                      </Stack.Item>
                      <Stack.Item>
                        {!!item.mass_craftable && (
                          <Button
                            minWidth="30px"
                            lineHeight={2.5}
                            align="center"
                            tooltip="Repeat this craft until you run out of ingredients."
                            tooltipPosition="top"
                            disabled={!craftable || busy}
                            icon="repeat"
                            iconSpin={!!busy}
                            onClick={() =>
                              act('make_mass', {
                                recipe: item.ref,
                              })
                            }
                          />
                        )}
                      </Stack.Item>
                    </Stack>
                  )}
                </Stack.Item>
                <Stack.Item>
                  {!!item.complexity && (
                    <Box color="gray" width="104px" lineHeight={1.5} mt={1}>
                      Complexity: {item.complexity}
                    </Box>
                  )}
                  {!!item.foodtypes && item.foodtypes.length > 0 && (
                    <Box color="gray" width="104px" lineHeight={1.5} mt={1}>
                      <Divider />
                      {item.foodtypes.map((foodtype) => (
                        <FoodtypeContent
                          key={item.ref + foodtype}
                          type={foodtype}
                          diet={diet}
                        />
                      ))}
                    </Box>
                  )}
                </Stack.Item>
              </Stack>
            </Stack.Item>
          </Stack>
        </Stack.Item>
      </Stack>
    </Section>
  );
}
