import { expect, it } from 'vitest';
import { number } from '@kit';
import { matchHours, readWrittenHours, uniqueHours, unreadThings } from './hoursMatch';

const names = ['Fridge', 'TV', 'A/C', 'Fan', 'Kettle'];
const row = (thing_name: string, hours_per_day: number) => ({ thing_name, hours_per_day });

it('reads number words for the appliance with the same amount and unit in the line', () => {
  const line = 'kettle five minutes, tv two hours';
  expect(readWrittenHours('five minutes', line, 'Kettle', names)).toBe(5 / 60);
  expect(readWrittenHours('two hours', line, 'TV', names)).toBe(2);
  expect(readWrittenHours('two hours', line, 'Kettle', names)).toBeUndefined();
  expect(readWrittenHours('five hours', line, 'Kettle', names)).toBeUndefined();
  expect(readWrittenHours('five minutes', 'kettle 5 minutes', 'Kettle', names)).toBeUndefined();
});

it.each([['one hour', 1], ['twenty hours', 20], ['twenty four hours', 24], ['twenty-four hours', 24]])(
  'reads %s with a unit', (words, hours) => {
    expect(readWrittenHours(words, `fridge ${words}`, 'Fridge', names)).toBe(hours);
  },
);

it('leaves misspellings, larger numbers, bare numbers, and ranges unread', () => {
  for (const words of ['tree hours', 'twenty-five hours', 'twenty five hours', 'five', '5-6 hours']) {
    expect(readWrittenHours(words, `fan ${words}`, 'Fan', names)).toBeUndefined();
    expect(number(words, ['hours'])).toBeUndefined();
  }
  expect(readWrittenHours('five hours', 'fan twenty five hours', 'Fan', names)).toBeUndefined();
  expect(unreadThings('fan tree hours', names, [])).toEqual(['Fan']);
  expect(unreadThings('fan 5-6 hours', names, [])).toEqual(['Fan']);
});

it('uses the list names for whole names given in upper case', () => {
  const items = [row('FRIDGE', 24), row('FAN', 6)];
  expect(matchHours(items, names)).toEqual({
    matched: [row('Fridge', 24), row('Fan', 6)], pick: [], refused: [],
  });
  expect(matchHours([row('AC', 3), row('frid', 24)], names).matched).toEqual([]);
});

it('keeps an unlisted name with unread hours out of the matches', () => {
  expect(number('5 horas', ['hours'])).toBeUndefined();
  expect(readWrittenHours('5 horas', 'ventilador 5 horas', 'ventilador', names)).toBeUndefined();
  expect(matchHours([row('ventilador', 5)], names)).toEqual({
    matched: [], pick: [row('ventilador', 5)], refused: [],
  });
});

it('keeps both readings refused when the line gives conflicting TV hours', () => {
  const items = [row('TV', 2), row('TV', 6)];
  const checked = uniqueHours(items, names);
  expect(checked.refused).toEqual(items);
  expect(checked.unique).toEqual([]);
  expect(unreadThings('TV 2 hours. No, TV 6 hours.', names, checked.unique, checked.conflicts)).toEqual(['TV']);
});
