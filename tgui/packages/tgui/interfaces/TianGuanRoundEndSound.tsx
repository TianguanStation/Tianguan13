// THIS IS A TIANGUAN UI FILE
// 模块：round_end_sound —— 管理员「回合结束音效 / 音乐」设置面板

import { useBackend } from '../backend';
import { Box, Button, Section, Stack } from 'tgui-core/components';
import { Window } from '../layouts';

type Track = {
  key: string;
  name: string;
};

type Data = {
  themes: Track[];
  music_tracks: Track[];
  using_random: boolean;
  using_default_music: boolean;
  current_sound_key: string | null;
  current_sound_name: string | null;
  current_music_key: string | null;
  current_music_name: string | null;
};

export const TianGuanRoundEndSound = () => {
  const { act, data } = useBackend<Data>();
  const {
    themes,
    music_tracks,
    using_random,
    using_default_music,
    current_sound_key,
    current_sound_name,
    current_music_key,
    current_music_name,
  } = data;
  return (
    <Window title="回合结束音效与音乐" width={560} height={760}>
      <Window.Content scrollable>
        <Section
          title="回合结束音效（世界重启时播放）"
          buttons={
            <Stack>
              <Stack.Item>
                <Button icon="stop" onClick={() => act('stop_preview')}>
                  停止试听
                </Button>
              </Stack.Item>
              <Stack.Item>
                <Button
                  icon="undo"
                  color="bad"
                  disabled={using_random}
                  onClick={() => act('reset')}
                >
                  重置为随机
                </Button>
              </Stack.Item>
            </Stack>
          }
        >
          <Box color={using_random ? 'label' : 'good'} mb={0.5}>
            {using_random
              ? '当前：随机轮换（回合结束时从 config/reboot_themes/ 随机挑一首）'
              : current_sound_name
                ? `当前：${current_sound_name}`
                : '当前：已自定义设置'}
          </Box>
          {themes.length === 0 ? (
            <Box color="label">
              （config/reboot_themes/ 里没有可用的音效文件）
            </Box>
          ) : (
            themes.map((theme) => {
              const isSelected = !using_random && theme.key === current_sound_key;
              return (
                <Stack key={theme.key} align="center" mt={0.5}>
                  <Stack.Item grow>
                    <Box bold={isSelected} color={isSelected ? 'good' : undefined}>
                      {theme.name}
                    </Box>
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="volume-up"
                      onClick={() => act('preview', { key: theme.key })}
                    >
                      试听
                    </Button>
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="check"
                      color="good"
                      selected={isSelected}
                      onClick={() => act('set', { key: theme.key })}
                    >
                      {isSelected ? '已启用' : '设为音效'}
                    </Button>
                  </Stack.Item>
                </Stack>
              );
            })
          )}
        </Section>

        <Section
          title="回合结束音乐（穿梭机抵达后播放）"
          buttons={
            <Stack>
              <Stack.Item>
                <Button icon="stop" onClick={() => act('stop_preview')}>
                  停止试听
                </Button>
              </Stack.Item>
              <Stack.Item>
                <Button
                  icon="undo"
                  color="bad"
                  disabled={using_default_music}
                  onClick={() => act('reset_music')}
                >
                  恢复默认（大厅音乐）
                </Button>
              </Stack.Item>
            </Stack>
          }
        >
          <Box color={using_default_music ? 'label' : 'good'} mb={0.5}>
            {using_default_music
              ? '当前：默认（穿梭机抵达后播放大厅音乐）'
              : current_music_name
                ? `当前：${current_music_name}`
                : '当前：已自定义结束音乐'}
          </Box>
          {music_tracks.length === 0 ? (
            <Box color="label">
              （config/title_music/sounds/ 里没有可用的音乐文件）
            </Box>
          ) : (
            music_tracks.map((track) => {
              const isSelected =
                !using_default_music && track.key === current_music_key;
              return (
                <Stack key={track.key} align="center" mt={0.5}>
                  <Stack.Item grow>
                    <Box bold={isSelected} color={isSelected ? 'good' : undefined}>
                      {track.name}
                    </Box>
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="volume-up"
                      onClick={() => act('preview_music', { key: track.key })}
                    >
                      试听
                    </Button>
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="check"
                      color="good"
                      selected={isSelected}
                      onClick={() => act('set_music', { key: track.key })}
                    >
                      {isSelected ? '已启用' : '设为结束音乐'}
                    </Button>
                  </Stack.Item>
                </Stack>
              );
            })
          )}
        </Section>
      </Window.Content>
    </Window>
  );
};
