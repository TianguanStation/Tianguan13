/**
 * 天关：变量面板（TGUI）
 * 右键 datum →「变量面板(tgui)」
 */
import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type VarEntry = {
  name: string;
  label: string;
  hint: string;
  known: number;
};

type VarGroup = { name: string; vars: VarEntry[] };

type VarValue = {
  kind: string;
  value: string;
  editable: number;
  changed: number;
  openable?: number;
  pick_resource?: number;
  options?: (string | { value: string; label: string })[];
};

type Data = {
  target: { name: string; type: string; ref: string };
  preview?: string;
  groups: VarGroup[];
  values: Record<string, VarValue>;
  can_edit: number;
  can_add?: number;
  list_unavailable?: number;
};

const KIND_COLOR: Record<string, string> = {
  text: 'label',
  num: 'average',
  path: 'purple',
  datum: 'purple',
  list: 'orange',
  null: 'grey',
  icon: 'teal',
  file: 'teal',
};

const KIND_LABEL: Record<string, string> = {
  text: '文本',
  num: '数字',
  path: '类型路径',
  datum: '对象',
  list: '列表',
  null: '空',
  icon: '图标',
  file: '文件',
};

/** 分组 → 「改完在哪一步生效」的通用说明 */
const GROUP_SCOPE: Record<string, string> = {
  基础: '引擎层字段：多数在赋值后立刻可见（名字、位置等），少数要等下一次 update_* 调用。',
  外观: '影响贴图/颜色/图层绘制。赋值后不会自动重绘，需要目标自己调用 update_appearance()/update_icon()（多数对象在你下次触发检视、移动、状态变化时会重绘）。',
  物理: '影响通行判定（CanPass/Bump）、弹道与爆炸、视线遮挡。移动/碰撞/射线在下一次判定时读取新值。',
  物品: '影响穿戴槽位、体积限制、伤害与音效。多数在「拿取/穿戴/攻击/播放音效」那一刻读取新值。',
  生物: '影响 Life() 每 tick 的状态机（血量、营养、姿态、燃烧等）。改完通常 1~2 个 tick 内体现在角色状态上。',
  机械: '影响 process() 与耗电结算。改完下一 tick / 下一次交互时生效；耗电类改动要等下一次电源结算。',
  特效: '影响光照、滤镜、粒子与音效。光照/滤镜类改动通常需要对象调用 update_appearance() 或重新 set_light() 才会刷新。',
  地形: '影响地图格：初始气体、抗爆阻挡、可攀爬/传送限制。地图与大气在初始化或下一次扩散时读取。',
  区域: '影响这块区域的供电、背景音与区域规则；改供电类变量后要等下一次电源结算。',
  试剂: '化学物质属性：体积、代谢速率、过量/成瘾阈值、味道。喝下/代谢时读取。',
  组件: '组件系统的去重与兼容标志，改完影响 attach/detach 时能否再挂同类组件。',
  其它: '未分组的变量：通常由具体代码路径读取，改完在该逻辑下次执行时生效。',
};

/** 一行变量 */
const VarRow = (props: {
  entry: VarEntry;
  value?: VarValue;
  canEdit: boolean;
  expanded: boolean;
  onToggle: () => void;
  onSet: (name: string, value: string) => void;
  onOpen: (name: string) => void;
  onPickResource: (name: string) => void;
}) => {
  const {
    entry,
    value,
    canEdit,
    expanded,
    onToggle,
    onSet,
    onOpen,
    onPickResource,
  } = props;
  const [draft, setDraft] = useState('');
  const current = value?.value ?? 'null';
  const kind = value?.kind ?? 'text';
  const locked = !canEdit || !value?.editable;
  const options = Array.isArray(value?.options) ? value.options : [];
  const hasOptions = !locked && options.length > 0;

  return (
    <Box mb={0.5}>
      <Stack align="center">
        <Stack.Item width="16rem">
          <Box bold color={value?.changed ? 'good' : undefined}>
            {entry.known ? entry.label : entry.name}
          </Box>
          {entry.known ? (
            <Box fontSize="0.78em" color="label">
              {entry.name}
            </Box>
          ) : (
            <Box fontSize="0.72em" color="label">
              未收录译名
            </Box>
          )}
        </Stack.Item>
        <Stack.Item width="4rem">
          <Box color={KIND_COLOR[kind] ?? 'label'} fontSize="0.8em">
            {KIND_LABEL[kind] ?? kind}
          </Box>
        </Stack.Item>
        <Stack.Item grow>
          {value?.pick_resource ? (
            <Button
              icon="folder-open"
              content={current}
              tooltip="选择资源文件"
              onClick={() => onPickResource(entry.name)}
            />
          ) : hasOptions ? (
            <Dropdown
              fluid
              options={options.map((opt) =>
                typeof opt === 'object'
                  ? { value: String(opt.value), displayText: opt.label }
                  : { value: opt, displayText: opt },
              )}
              selected={current}
              onSelected={(picked) => onSet(entry.name, String(picked))}
            />
          ) : (
            <Input
              fluid
              value={locked ? '' : draft}
              placeholder={
                locked
                  ? current
                  : kind === 'null'
                    ? '当前：null（可填 数字 / TRUE / /类型路径 / 文本）'
                    : `当前：${current}`
              }
              disabled={locked}
              onChange={setDraft}
              onEnter={() => draft !== '' && onSet(entry.name, draft)}
            />
          )}
        </Stack.Item>
        <Stack.Item>
          {!hasOptions && !locked && !value?.pick_resource ? (
            <Button
              icon="check"
              tooltip="应用输入框里的值"
              disabled={locked || draft === ''}
              onClick={() => onSet(entry.name, draft)}
            />
          ) : null}
          {value?.openable ? (
            <Button
              icon="arrow-right"
              tooltip="打开这个对象或列表"
              onClick={() => onOpen(entry.name)}
            />
          ) : null}
          <Button
            icon="question"
            tooltip="这个变量是干什么的、在哪生效"
            onClick={onToggle}
          />
        </Stack.Item>
      </Stack>
      {expanded ? (
        <Box mt={0.5} mb={1} p={1} backgroundColor="rgba(255,255,255,0.05)">
          <Box>
            <Box inline bold>
              {entry.label}
            </Box>
            <Box inline color="label">
              {' '}
              ({entry.name})
            </Box>
          </Box>
          <Box color="label" fontSize="0.9em" mt={0.25}>
            说明：
            {entry.hint ||
              '未收录这条变量的说明（可直接填值，行为由代码读取）。'}
          </Box>
          <Box color="label" fontSize="0.9em">
            类型：{KIND_LABEL[kind] ?? kind} · 当前值：{current}
          </Box>
        </Box>
      ) : null}
    </Box>
  );
};

export const TianGuanVVEditor = () => {
  const { act, data } = useBackend<Data>();
  const [search, setSearch] = useState('');
  const [expanded, setExpanded] = useState<string | null>(null);
  const [newKey, setNewKey] = useState('');
  const [newValue, setNewValue] = useState('');

  const groups = Array.isArray(data.groups) ? data.groups : [];
  const values = data.values ?? {};
  const needle = search.trim().toLowerCase();

  return (
    <Window title="变量面板" width={900} height={700}>
      <Window.Content scrollable>
        <Section>
          <Stack align="center">
            {data.preview ? (
              <Stack.Item>
                <img
                  src={`data:image/png;base64,${data.preview}`}
                  width={48}
                  height={48}
                  style={{ imageRendering: 'pixelated' }}
                />
              </Stack.Item>
            ) : null}
            <Stack.Item grow>
              <Box bold>{data.target?.name}</Box>
              <Box fontSize="0.85em" color="label">
                {data.target?.type} · {data.target?.ref}
              </Box>
            </Stack.Item>
            <Stack.Item>
              <Button
                icon="rotate"
                content="刷新"
                onClick={() => act('refresh')}
              />
              <Button
                icon="code"
                content={
                  data.target?.type === '/list'
                    ? '所属对象的原版 VV'
                    : '原版 VV'
                }
                onClick={() => act('open_vv')}
              />
            </Stack.Item>
          </Stack>
        </Section>

        {data.list_unavailable ? (
          <NoticeBox color="orange">
            列表已失效。可刷新或返回所属对象查看。
          </NoticeBox>
        ) : !data.can_edit ? (
          <NoticeBox color="orange">当前只能查看。</NoticeBox>
        ) : null}

        <Section>
          <Input
            fluid
            placeholder="搜索变量名 / 中文名…"
            value={search}
            onChange={setSearch}
          />
        </Section>

        {data.can_add ? (
          <Section title="添加或更新列表键值">
            <Stack align="center">
              <Stack.Item width="16rem">
                <Input
                  fluid
                  placeholder="键名（如 new_key）"
                  value={newKey}
                  onChange={setNewKey}
                />
              </Stack.Item>
              <Stack.Item grow>
                <Input
                  fluid
                  placeholder="值（数字 / TRUE / /类型路径 / 文本）"
                  value={newValue}
                  onChange={setNewValue}
                />
              </Stack.Item>
              <Stack.Item>
                <Button
                  icon="plus"
                  content="添加"
                  disabled={newKey.trim() === ''}
                  onClick={() => {
                    act('add_var', { key: newKey.trim(), value: newValue });
                    setNewKey('');
                    setNewValue('');
                  }}
                />
              </Stack.Item>
            </Stack>
          </Section>
        ) : null}

        {groups.map((group) => {
          const rows = (group.vars ?? []).filter((entry) => {
            if (!Object.hasOwn(values, entry.name)) {
              return false;
            }
            if (!needle) {
              return true;
            }
            return (
              entry.name.toLowerCase().includes(needle) ||
              entry.label.toLowerCase().includes(needle)
            );
          });
          if (!rows.length) {
            return null;
          }
          return (
            <Section key={group.name} title={`${group.name}（${rows.length}）`}>
              <Box color="label" fontSize="0.85em" mb={0.75}>
                {GROUP_SCOPE[group.name] ?? GROUP_SCOPE['其它']}
              </Box>
              {rows.map((entry) => (
                <VarRow
                  key={entry.name}
                  entry={entry}
                  value={values[entry.name]}
                  canEdit={!!data.can_edit}
                  expanded={expanded === entry.name}
                  onToggle={() =>
                    setExpanded(expanded === entry.name ? null : entry.name)
                  }
                  onSet={(name, value) => act('set_var', { name, value })}
                  onOpen={(name) => act('open_value', { name })}
                  onPickResource={(name) => act('pick_resource', { name })}
                />
              ))}
            </Section>
          );
        })}
      </Window.Content>
    </Window>
  );
};
