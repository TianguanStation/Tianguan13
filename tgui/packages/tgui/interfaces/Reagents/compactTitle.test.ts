import { expect, test } from 'bun:test';
import { compactReagentTitle } from './compactTitle';

test('compact a bilingual title with the original name kept verbatim', () => {
  expect(compactReagentTitle('Sample 2+', 'Sample 2+（ 示例 ）')).toBe(
    'Sample 2+ 示例',
  );
});

test('leave untranslated, unrelated and incomplete labels alone', () => {
  for (const display of [
    undefined,
    '',
    'Sample',
    '示例',
    'Sample (示例)',
    'sample（示例）',
    'Another Sample（示例）',
    'Sample（示例） II',
    'Sample（）',
    'Sample（ ）',
    'Sample（示例',
    'Sample（示例）（别名）',
  ]) {
    expect(compactReagentTitle('Sample', display)).toBeUndefined();
  }
  expect(compactReagentTitle('', '（示例）')).toBeUndefined();
});
