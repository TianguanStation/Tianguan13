// THIS IS A TIANGUAN UI FILE
import { Button } from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type GuestLoginNoticeData = {
  title: string;
  body: string;
  confirm_label: string;
};

const MIN_SCREEN_FRACTION = 2 / 3;

/** Keep the notice at least two thirds of the game screen in both dimensions. */
function getNoticeWindowSize(): { width: number; height: number } {
  const screenWidth = window.screen?.availWidth || window.innerWidth || 1280;
  const screenHeight = window.screen?.availHeight || window.innerHeight || 720;
  return {
    width: Math.max(480, Math.ceil(screenWidth * MIN_SCREEN_FRACTION)),
    height: Math.max(360, Math.ceil(screenHeight * MIN_SCREEN_FRACTION)),
  };
}

/** Guest login notice: the only available action is acknowledging and leaving the game. */
export const GuestLoginNotice = () => {
  const { act, data } = useBackend<GuestLoginNoticeData>();
  const { title, body, confirm_label } = data;
  const { width, height } = getNoticeWindowSize();

  return (
    <Window width={width} height={height} canClose={false}>
      <Window.Content fitted>
        <div
          style={{
            alignItems: 'center',
            boxSizing: 'border-box',
            display: 'flex',
            flexDirection: 'column',
            height: '100%',
            overflow: 'auto',
            padding: '20px 48px 36px',
            textAlign: 'center',
          }}
        >
          <div
            aria-hidden="true"
            style={{
              color: '#ff3b30',
              fontSize: 'clamp(80px, 15vh, 132px)',
              fontWeight: 900,
              lineHeight: 1,
              textShadow: '0 0 28px rgb(255 59 48 / 50%)',
            }}
          >
            !
          </div>
          <h1
            style={{
              color: 'var(--color-text)',
              fontSize: '38px',
              fontWeight: 700,
              lineHeight: 1.35,
              margin: '12px 0 0',
            }}
          >
            {title}
          </h1>
          <div
            style={{
              fontSize: '28px',
              lineHeight: 1.65,
              marginTop: '18px',
              maxWidth: '1000px',
            }}
          >
            {body}
          </div>
          <div style={{ marginTop: 'auto', paddingTop: '24px' }}>
            <Button
              color="red"
              onClick={() => act('confirm')}
              style={{
                fontSize: '26px',
                fontWeight: 700,
                lineHeight: 1.4,
                minWidth: '320px',
                padding: '14px 64px',
              }}
            >
              {confirm_label}
            </Button>
          </div>
        </div>
      </Window.Content>
    </Window>
  );
};
