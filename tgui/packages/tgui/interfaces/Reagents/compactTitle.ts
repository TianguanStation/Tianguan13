/** Shorten only an exact bilingual label. Never derive an action ID from it. */
export function compactReagentTitle(title: string, display?: string) {
  if (!title || !display?.startsWith(title + '（') || !display.endsWith('）')) {
    return;
  }

  const translation = display.slice(title.length + 1, -1).trim();
  if (!translation || /[（）]/.test(translation)) {
    return;
  }
  return title + ' ' + translation;
}
