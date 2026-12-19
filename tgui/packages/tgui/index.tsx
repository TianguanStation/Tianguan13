/**
 * @file
 * @copyright 2020 Aleksej Komarov
 * @license MIT
 */

// Themes
import './styles/main.scss';
import './styles/themes/clockwork.scss'; // SKYRAT EDIT ADDITION
import './styles/themes/ammoworkbench.scss'; // BUBBER EDIT: ammo workbench theme

import { setupGlobalEvents } from 'tgui-core/events';
import { setupHotKeys } from 'tgui-core/hotkeys';
import { captureExternalLinks } from 'tgui-core/links';
import { setupHotReloading } from 'tgui-dev-server/link/client';
import { App } from './App';
import { setDebugHotKeys } from './debug/use-debug';
import { bus } from './events/listeners';
import { render } from './renderer';
import { createStackAugmentor } from './stack';

const FLOATING_SCROLL_GUARD_KEY = '__tguiFloatingScrollGuard__';
const SCROLLABLE_OVERFLOW_VALUES = new Set(['auto', 'scroll', 'overlay']);

function getEventElement(target: EventTarget | null): Element | null {
  if (target instanceof Element) {
    return target;
  }
  if (target instanceof Node) {
    return target.parentElement;
  }
  return null;
}

function normalizeWheelDelta(
  event: WheelEvent,
  delta: number,
  pageSize: number,
): number {
  if (event.deltaMode === WheelEvent.DOM_DELTA_LINE) {
    return delta * 16;
  }
  if (event.deltaMode === WheelEvent.DOM_DELTA_PAGE) {
    return delta * pageSize;
  }
  return delta;
}

function findOpenDropdownMenu(): HTMLElement | null {
  const openMenu = document.querySelector(
    '.Floating.Dropdown__menu--wrapper[data-transition="open"] .Dropdown__menu',
  );
  if (openMenu instanceof HTMLElement) {
    return openMenu;
  }
  const menus = document.querySelectorAll('.Floating .Dropdown__menu');
  for (const menu of menus) {
    if (!(menu instanceof HTMLElement)) {
      continue;
    }
    const wrapper = menu.closest('.Floating');
    if (wrapper?.getAttribute('data-transition') === 'close') {
      continue;
    }
    const rect = menu.getBoundingClientRect();
    if (rect.width > 0 && rect.height > 0) {
      return menu;
    }
  }
  return null;
}

function setupFloatingScrollContainment() {
  const win = window as unknown as Record<string, boolean | undefined>;
  if (win[FLOATING_SCROLL_GUARD_KEY]) {
    return;
  }
  win[FLOATING_SCROLL_GUARD_KEY] = true;

  // Prevent wheel scroll inside Floating overlays (or over an open Dropdown's
  // control) from chaining to ancestor scroll containers and triggering
  // @floating-ui's ancestorScroll dismiss.
  document.addEventListener(
    'wheel',
    (event: WheelEvent) => {
      if (
        event.defaultPrevented ||
        event.ctrlKey ||
        event.metaKey ||
        event.altKey
      ) {
        return;
      }

      const targetEl = getEventElement(event.target);
      if (!targetEl) {
        return;
      }

      if (targetEl.closest('.Dropdown__control, .Dropdown__input-wrapper')) {
        const menu = findOpenDropdownMenu();
        if (menu) {
          const dy = normalizeWheelDelta(
            event,
            event.deltaY,
            menu.clientHeight || 200,
          );
          if (dy !== 0 && menu.scrollHeight > menu.clientHeight + 1) {
            menu.scrollTop += dy;
          }
          event.preventDefault();
          return;
        }
      }

      const floating = targetEl.closest('.Floating');
      if (!floating) {
        return;
      }

      const dx = event.deltaX;
      const dy = event.deltaY;
      if (dx === 0 && dy === 0) {
        return;
      }

      let canScroll = false;
      let el: Element | null = targetEl;
      while (el) {
        const style = window.getComputedStyle(el);
        if (
          dy !== 0 &&
          SCROLLABLE_OVERFLOW_VALUES.has(style.overflowY) &&
          el.scrollHeight > el.clientHeight + 1
        ) {
          if (
            (dy < 0 && el.scrollTop > 0) ||
            (dy > 0 && el.scrollTop + el.clientHeight < el.scrollHeight - 1)
          ) {
            canScroll = true;
            break;
          }
        }
        if (
          dx !== 0 &&
          SCROLLABLE_OVERFLOW_VALUES.has(style.overflowX) &&
          el.scrollWidth > el.clientWidth + 1
        ) {
          if (
            (dx < 0 && el.scrollLeft > 0) ||
            (dx > 0 && el.scrollLeft + el.clientWidth < el.scrollWidth - 1)
          ) {
            canScroll = true;
            break;
          }
        }
        if (el === floating) {
          break;
        }
        el = el.parentElement;
      }

      if (!canScroll) {
        event.preventDefault();
      }
    },
    { passive: false },
  );

  // Stop clicks on Dropdown menu scrollbars/chrome (outside entries) in capture
  // phase so Floating's closeAfterInteract onClick never dismisses the menu.
  document.addEventListener(
    'click',
    (event: MouseEvent) => {
      const targetEl = getEventElement(event.target);
      if (!targetEl) {
        return;
      }
      if (
        targetEl.closest('.Dropdown__menu, .Dropdown__menu--wrapper') &&
        !targetEl.closest('.Dropdown__menu--entry')
      ) {
        event.stopPropagation();
      }
    },
    true,
  );
}

function setupApp() {
  // Delay setup
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', setupApp);
    return;
  }
  window.__augmentStack__ = createStackAugmentor();

  setupGlobalEvents();
  setupHotKeys({
    keyUpVerb: 'KeyUp',
    keyDownVerb: 'KeyDown',
    // In the future you could send a winget here to get mousepos/size from the map here if it's necessary
    verbParamsFn: (verb, key) => `${verb} "${key}" 0 0 0 0`,
  });
  captureExternalLinks();
  setupFloatingScrollContainment();

  Byond.subscribe((type, payload) => bus.dispatch({ type, payload }));

  render(<App />);

  // Enable hot module reloading
  if (import.meta.webpackHot) {
    setDebugHotKeys();
    setupHotReloading();
    import.meta.webpackHot.accept(['./layouts', './routes', './App'], () =>
      render(<App />),
    );
  }
}

setupApp();
