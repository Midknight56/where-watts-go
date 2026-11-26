import rules from '../rules/writing-words.json';
import type { CutText, NoteCase } from './slots';

const cutStart = rules.cut.join(' ').replace(/^s/, 'S') + ' ';
const noteWords = new Set(rules.note);
const numberWords = new Set(rules.numbers);
const nameWord = /[\p{L}\p{M}\p{N}]+/gu;
const nameForm = new RegExp('^' + rules.cut_name_pattern + '$', 'u');
const nameWords = (name: string) => name.toLowerCase().match(nameWord) ?? [];

export function checkCutTip(cut: CutText, names: readonly string[]): boolean {
  const first = names[0];
  if (!first || cut.thing_name !== first || cut.text !== cutStart + first + '.') return false;
  const words = nameWords(first);
  if (nameForm.exec(first)?.[0] !== first || cut.text.split(' ').length > 12
      || words.some(word => numberWords.has(word))) return false;
  const mentioned = ` the ${words.join(' ')} `;
  return names.slice(1).every(name => !mentioned.includes(` ${nameWords(name).join(' ')} `));
}

export function selectCutTip(cuts: readonly CutText[], names: readonly string[], device: boolean) {
  const candidates = device ? cuts.filter(cut => cut.thing_name === names[0]) : cuts;
  const [cut] = candidates;
  return candidates.length === 1 && cut && checkCutTip(cut, names) ? cut : null;
}

export function checkNoteRequest(body: string, kind: NoteCase): boolean {
  if (!body.startsWith('Could you please ') || !/[?.]$/.test(body) || /[^a-z ?.]/.test(body.slice(1))) return false;
  const words = body.slice(0, -1).toLowerCase().split(' ');
  const topic = kind === 'estimated' ? ['estimate', 'estimated'] : ['reading', 'readings'];
  return words.length <= 25 && words.every(word => noteWords.has(word)) && topic.some(word => words.includes(word));
}
