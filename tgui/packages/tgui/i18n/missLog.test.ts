import { expect, mock, test } from 'bun:test';

import { configAtom, store } from '../events/store';
import { flushMisses, recordMiss } from './missLog';

test('sends misses inside the BYOND payload and keeps reused UI windows separate', () => {
  const previousConfig = store.get(configAtom);
  const originalSendMessage = Byond.sendMessage;
  const sendMessage = mock((..._args: unknown[]) => {});
  Byond.sendMessage = sendMessage;
  const text = 'Fixture untranslated label';

  try {
    store.set(configAtom, {
      ...previousConfig,
      interface: { name: 'MissFixtureOne' },
      i18nLogMisses: true,
      uiId: 10,
    } as never);
    recordMiss(text);
    recordMiss(text);

    store.set(configAtom, {
      ...previousConfig,
      interface: { name: 'MissFixtureTwo' },
      i18nLogMisses: true,
      uiId: 11,
    } as never);
    recordMiss(text);
    flushMisses();

    expect(sendMessage.mock.calls).toEqual([
      ['i18n/miss', { misses: [text], uiId: 10 }],
      ['i18n/miss', { misses: [text], uiId: 11 }],
    ]);

    sendMessage.mockClear();
    const longMisses = Array.from(
      { length: 12 },
      (_, i) => `Long display text ${'" % '.repeat(40)}${i}`,
    );
    for (const miss of longMisses) {
      recordMiss(miss);
    }
    flushMisses();
    const batches = sendMessage.mock.calls.map(
      ([, payload]) => payload as { misses: string[] },
    );
    expect(batches.length).toBeGreaterThan(1);
    expect(batches.flatMap(({ misses }) => misses)).toEqual(longMisses);
    for (const batch of batches) {
      expect(encodeURIComponent(JSON.stringify(batch)).length).toBeLessThan(2048);
    }
  } finally {
    flushMisses();
    store.set(configAtom, previousConfig);
    Byond.sendMessage = originalSendMessage;
  }
});
