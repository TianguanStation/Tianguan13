import { Button } from 'tgui-core/components';
import { usePanelT } from './i18n'; // ZH EDIT ADDITION - I18N

let url: string | null = null;

setInterval(() => {
  Byond.winget('', 'url').then((currentUrl) => {
    // Sometimes, for whatever reason, BYOND will give an IP with a :0 port.
    if (currentUrl && !currentUrl.match(/:0$/)) {
      url = currentUrl;
    }
  });
}, 5000);

export function ReconnectButton() {
  const t = usePanelT(); // ZH EDIT ADDITION - I18N
  if (!url) {
    return null;
  }

  return (
    <>
      <Button
        color="white"
        onClick={() => {
          Byond.command('.reconnect');
        }}
      >
        {t('Reconnect')}
      </Button>
      <Button
        color="white"
        icon="power-off"
        tooltip={t('Relaunch game')}
        tooltipPosition="bottom-end"
        onClick={() => {
          location.href = `byond://${url}`;
          Byond.command('.quit');
        }}
      />
    </>
  );
}
