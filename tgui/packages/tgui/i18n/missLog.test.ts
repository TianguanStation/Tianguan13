import { expect, mock, test } from 'bun:test';

import { configAtom, store } from '../events/store';
import { flushMisses, isMissCandidate, recordMiss } from './missLog';
import policy from './policy.json';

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

test('filters SI/game unit readouts and keypad masks while keeping real UI text', () => {
  const rejected = [
    '101.34 kPa',
    '747.416 MeV',
    '-3.386 MeV',
    '570 kW',
    '74.25 K',
    '0.00 moles',
    '0.50 x',
    'x2.5',
    '50 cr',
    '400 kJ',
    '{0} kPa',
    '{0}101.3 kPa',
    'CODE: *----',
    'TIME: 180--',
  ];
  for (const sample of rejected) {
    expect(isMissCandidate(sample)).toBe(false);
  }

  const accepted = [
    '20 melee hits',
    '1.7 shots',
    'Enable Power',
    'Fixture untranslated label',
    'CRYSTAL DELAMINATION IMMINENT',
  ];
  for (const sample of accepted) {
    expect(isMissCandidate(sample)).toBe(true);
  }
});

test('skips interfaces listed in policy.payload_skip_interfaces', () => {
  const previousConfig = store.get(configAtom);
  const originalSendMessage = Byond.sendMessage;
  const sendMessage = mock((..._args: unknown[]) => {});
  Byond.sendMessage = sendMessage;

  try {
    for (const interfaceName of policy.payload_skip_interfaces) {
      store.set(configAtom, {
        ...previousConfig,
        interface: { name: interfaceName },
        i18nLogMisses: true,
        uiId: 99,
      } as never);
      recordMiss(`Skipped panel text for ${interfaceName}`);
    }
    flushMisses();
    expect(sendMessage.mock.calls).toEqual([]);
  } finally {
    flushMisses();
    store.set(configAtom, previousConfig);
    Byond.sendMessage = originalSendMessage;
  }
});
