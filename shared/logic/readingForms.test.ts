import { expect, it } from 'vitest';
import { number } from '@kit';
import { billNumberWords, checkBill, type BillAnswer } from './billCheck';
import { readWrittenHours } from './hoursMatch';
import { checkLabel, quotesNumber } from './labelCheck';

const blankBill: BillAnswer = {
  period_start: null, period_end: null, kwh_billed: null, total_amount: null,
  fixed_charges: null, reading_kind: null, prev_reading: null, curr_reading: null,
};

function total(value: number, quote: string) {
  const result = checkBill(`Amount due ${quote}`, { ...blankBill, total_amount: { value, quote } });
  return result.ok ? result.bill.total_amount : result.partial.total_amount;
}

it.each([['71,22 $', 71.22, 7122], ['58,17', 58.17, 5817]])(
  'reads the decimal comma in %s', (words, value, cents) => {
    expect(total(value, words)).toBe(cents);
    expect(billNumberWords(words, true)).toBe(words.replace(',', '.'));
  },
);

it.each(['CA', 'US', 'C'])('reads the currency prefix %s', prefix => {
  expect(billNumberWords(`${prefix}$1,204.55`, true)).toBe('$1,204.55');
  expect(total(1204.55, `${prefix}$1,204.55`)).toBe(120455);
});

it('keeps the comma thousands mark', () => {
  expect(total(1204.55, '1,204.55')).toBe(120455);
  expect(quotesNumber('8,940 kWh', { value: 8940, quote: '8,940 kWh' })).toBe(true);
});

it.each([['90 min', 1.5], ['90 minutes', 1.5], ['45 mins', 0.75]])(
  'reads %s only for the thing with the same minutes', (words, hours) => {
    const names = ['Fan', 'Light'];
    expect(readWrittenHours(words, `fan ${words}, light 12 hours/day`, 'Fan', names)).toBe(hours);
    expect(readWrittenHours(words, `fan 12 hours/day, light ${words}`, 'Fan', names)).toBeUndefined();
    expect(readWrittenHours(words, 'fan 12 min', 'Fan', names)).toBeUndefined();
    expect(readWrittenHours(words, `fan ${hours} hours`, 'Fan', names)).toBeUndefined();
  },
);

it('leaves ranges unread', () => {
  expect(number('5-6 hours', ['hours'])).toBeUndefined();
  expect(readWrittenHours('6 min', 'fan 5-6 min', 'Fan', ['Fan'])).toBeUndefined();
});

it('joins space thousands beside a label or currency sign', () => {
  const quote = 'TOTAL kWh: 1 015';
  expect(quotesNumber(quote, { value: 1015, quote })).toBe(true);
  expect(quotesNumber(quote, { value: 15, quote: '015' })).toBe(false);
  expect(total(40000, '40 000 $')).toBe(4000000);
  expect(billNumberWords('1 015', false, quote)).toBe('1015');
  expect(billNumberWords('1 015', false)).toBe('1 015');
  for (const text of ['2 15 kWh', '1 015 kWh']) {
    expect(quotesNumber(text, { value: Number(text.replace(/\D/g, '')), quote: text })).toBe(false);
  }
});

it('refuses a voltage taken from the wrong digits', () => {
  const quote = 'Model 2200W 220-240V';
  expect(number('220-240', ['V'])).toBeUndefined();
  expect(checkLabel(quote, { watts: null, volts: { value: 220, quote: '2200W' }, amps: null, kwh_per_year: null })
    .refused).toContain('volts');
});
