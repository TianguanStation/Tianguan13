import { Suspense, useEffect, useState } from 'react';
import { NoticeBox, Stack } from 'tgui-core/components';
import { exhaustiveCheck } from 'tgui-core/exhaustive';
import { fetchRetry } from 'tgui-core/http';

import { resolveAsset } from '../../assets';
import { useBackend } from '../../backend';
import { Window } from '../../layouts';
import { logger } from '../../logging';
import { LoadingScreen } from '../common/LoadingScreen';
import { CharacterPreferenceWindow } from './CharacterPreferences';
import { GamePreferenceWindow } from './GamePreferences';
import {
  GamePreferencesSelectedPage,
  type PreferencesMenuData,
  PrefsWindow,
  type ServerData,
} from './types';
import { RandomToggleState } from './useRandomToggleState';
// ZH EDIT ADDITION - I18N
import { mergeCatalogOverlay } from '../../i18n/catalog';
import { ServerPrefs } from './useServerPrefs';

export function PreferencesMenu(props) {
  return (
    <Window width={1100} height={790}>
      {/* BUBBER change line 23 bigger char setup */}
      <Window.Content>
        <Suspense fallback={<LoadingScreen />}>
          <PrefsWindowInner />
        </Suspense>
      </Window.Content>
    </Window>
  );
}

/** We're abstracting this by one level to use Suspense */
function PrefsWindowInner(props) {
  const { data } = useBackend<PreferencesMenuData>();
  const { window } = data;

  const [serverData, setServerData] = useState<ServerData>();
  const randomization = useState(false);

  useEffect(() => {
    fetchRetry(resolveAsset('preferences.json'))
      .then((response) => response.json())
      .then((data) => {
        // ZH EDIT ADDITION - I18N: 这个 asset 单独 fetch、不经负载，译文随它一起下发
        // （值本身保持 canonical English），在这里并进目录 overlay 供渲染期查表。
        if (data?.i18n) {
          mergeCatalogOverlay(data.i18n);
        }
        setServerData(data);
      })
      .catch((error) => {
        logger.log('Failed to fetch preferences.json', error);
      });
  }, []);

  let content;
  let title;
  switch (window) {
    case PrefsWindow.Character:
      content = <CharacterPreferenceWindow />;
      title = 'Character Preferences';
      break;
    case PrefsWindow.Game:
      content = <GamePreferenceWindow />;
      title = 'Game Preferences';
      break;
    case PrefsWindow.Keybindings:
      content = (
        <GamePreferenceWindow
          startingPage={GamePreferencesSelectedPage.Keybindings}
        />
      );
      title = 'Keybindings';
      break;
    default:
      exhaustiveCheck(window);
  }

  return (
    <ServerPrefs.Provider value={serverData}>
      <RandomToggleState.Provider value={randomization}>
        {data.profile_read_only ? (
          <Stack vertical fill>
            <Stack.Item>
              <NoticeBox danger>
                角色档案暂时只读，本次修改无法保存。请通过游戏内管理员求助或反馈中心说明时间和操作步骤。请勿公开账号信息或上传存档。
              </NoticeBox>
            </Stack.Item>
            <Stack.Item grow>{content}</Stack.Item>
          </Stack>
        ) : (
          content
        )}
      </RandomToggleState.Provider>
    </ServerPrefs.Provider>
  );
}
