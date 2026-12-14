import { useBackend } from 'tgui/backend';
import { getCurrentLocale } from 'tgui/i18n/catalog';
import { Box, Button } from 'tgui-core/components';

import type { PreferencesMenuData } from '../../../../types';
import type {
  FeatureChoiced,
  FeatureChoicedServerData,
  FeatureValueProps,
} from '../../base';
import { FeatureDropdownInput } from '../../dropdowns';

function AnnouncerInput(
  props: FeatureValueProps<string, string, FeatureChoicedServerData>,
) {
  const zh = getCurrentLocale().startsWith('zh');
  const station = props.value === 'Use Station Default';
  const enabled = props.character_preferences.game_preferences.sound_announcements;
  const { act, data } = useBackend<PreferencesMenuData>();
  const preview = (sample: string) =>
    act('preview_announcer_welcome', {
      slot: data.active_slot,
      selection: props.value,
      sample,
    });
  return (
    <Box>
      <FeatureDropdownInput {...props} />
      <Box mt={0.5} color="label" fontSize="0.9em">
        {station
          ? zh
            ? '跟随本站，通常使用 Lait。可选 Bubber 找回经典开局欢迎音。'
            : 'Follows the station, normally Lait. Choose Bubber for the classic welcome.'
          : props.value === 'Bubber'
            ? zh
              ? 'Bubber 使用经典开局欢迎音，和本站通常使用的 Lait 不同。'
              : 'Bubber uses the classic welcome, distinct from the usual station voice, Lait.'
            : zh
              ? '想听经典开局欢迎音？请选择 Bubber。'
              : 'Choose Bubber for the classic welcome.'}
      </Box>
      <Box mt={0.25} color={enabled ? 'label' : 'average'} fontSize="0.9em">
        {enabled
          ? zh
            ? '此选择适用于所有角色。特殊轮次可能覆盖个人选择。'
            : 'Applies to all characters. Round traits can override this choice.'
          : zh
            ? '公告声音已关闭。请先开启 Enable announcement sounds。'
            : 'Audio is muted. Turn on Enable announcement sounds first.'}
      </Box>
      <Box mt={0.5}>
        <Button
          icon="play"
          disabled={!enabled}
          tooltip={zh ? '只为你播放，不更改选择' : 'Only you hear it. No changes are saved.'}
          onClick={() => preview('Bubber')}
        >
          {zh ? '试听 Bubber' : 'Hear Bubber'}
        </Button>
        {!station && props.value !== 'Bubber' && (
          <Button
            icon="play"
            disabled={!enabled}
            tooltip={zh ? '试听所选音源的第一段欢迎音' : 'First welcome from this voice pack'}
            onClick={() => preview(props.value)}
          >
            {zh ? '试听所选' : 'Hear selection'}
          </Button>
        )}
        <Button
          icon="stop"
          tooltip={zh ? '停止试听' : 'Stop preview'}
          onClick={() => act('stop_announcer_preview', { slot: data.active_slot })}
        />
      </Box>
    </Box>
  );
}

export const preferred_announcer: FeatureChoiced = {
  name: 'Announcer Preference',
  category: 'SOUND',
  description: 'Choose your preferred announcer for all characters.',
  component: AnnouncerInput,
};
