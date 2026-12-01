import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('./miss-scan.mjs', import.meta.url));
const event = (n, source, text, location) =>
  `[test] i18n-miss-v2 ${JSON.stringify({ n, source, text, ...location })}`;

test('joins old and new evidence without double-counting sites or losing separators', () => {
  const temp = mkdtempSync(path.join(os.tmpdir(), 'miss-scan-test-'));
  try {
    const first = path.join(temp, 'round-1.log');
    const second = path.join(temp, 'round-2.log');
    const text = 'zaqxv diagnostic specimen';
    const compound = 'diagnostic || separator\nnext line';
    writeFileSync(first, [
      `[test] n=1 src=fallback | ${text} || 整行: sample || raw delimiter`,
      event(2, 'capture', text, { origin: '_root.5fb7490182fcd8b8', slot: 0 }),
      event(3, 'tgui', text, { origin: 'TGUI Demo', field: 'data.desc' }),
      event(10, 'arg', text),
      event(1, 'tgui-ui', compound, { origin: 'TGUI Demo', field: 'render' }),
      event(1, 'tgui', 'Exit', { origin: 'TGUI Demo', field: 'data.label' }),
      event(2, 'fallback', 'Exit'),
      event(1, 'tgui', 'Cancel', { origin: 'TGUI Demo', field: 'data.label' }),
    ].join('\n'));
    writeFileSync(second, [
      `[test] n=1 src=arg | ${text} || 来源: _root.5fb7490182fcd8b8 || 参数: {2}`,
      `[test] n=1 src=display | ${compound.split('\n')[1]} || 来源: /obj/item/crowbar`,
    ].join('\n'));
    const result = spawnSync(process.execPath, [script, '--json', first, second], { encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
    const report = JSON.parse(result.stdout);
    const rows = Object.values(report).flat();
    const row = rows.find((entry) => entry.text === text);
    assert.equal(row.count, 11);
    assert.ok(row.hints.includes('整行: sample || raw delimiter'));
    assert.deepEqual(row.locations.map(({ source, slot, field }) => [source, slot, field]), [
      ['capture', 0, null],
      ['tgui', null, 'data.desc'],
      ['arg', 2, null],
    ]);
    assert.ok(row.locations[0].scopes.length);
    assert.ok(rows.some((entry) => entry.text === compound));
    assert.ok(!report['前端已覆盖'].some((entry) => entry.text === 'Exit'));
    assert.ok(report['前端已覆盖'].some((entry) => entry.text === 'Cancel'));
    assert.ok(rows.some((entry) => entry.text === 'next line' && entry.locations[0].key));
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
});

test('writes complete JSON to a pipe even when the report is large', () => {
  const input = Array.from({ length: 800 }, (_, i) =>
    event(1, 'tgui-ui', `diagnostic specimen ${i}`, { origin: 'TGUI Demo' }),
  ).join('\n');
  const result = spawnSync(process.execPath, [script, '--json'], { input, encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(Object.values(JSON.parse(result.stdout)).flat().length, 800);
});
