import { expect, it } from 'vitest';
import { checkLabel, exactQuote, quotesNumber, type LabelAnswer } from './labelCheck';

const blank: LabelAnswer = { watts: null, volts: null, amps: null, kwh_per_year: null };

it.each([
  ['60W', '230V', '60 W', '230 V'],
  ['60 W', '230 V', '60W', '230V'],
])('keeps the source quotes %s and %s', (watts, volts, phoneWatts, phoneVolts) => {
  expect(checkLabel(`Rated ${watts} ${volts}`, {
    ...blank, watts: { value: 60, quote: phoneWatts }, volts: { value: 230, quote: phoneVolts },
  })).toEqual({
    facts: { ...blank, watts: { value: 60, quote: watts }, volts: { value: 230, quote: volts } },
    refused: [],
    flag: null,
  });
});

it.each(['w', 'v', 'A', 'KWh', 'hZ', 'Ma'])('accepts the unit %s in the case written', unit => {
  const result = checkLabel(`Rated +60.5${unit}`, {
    ...blank, watts: { value: 60.5, quote: `Rated +60.5 ${unit}` },
  });
  expect(result.facts.watts).toEqual({ value: 60.5, quote: `Rated +60.5${unit}` });
});

it.each([
  ['60W', '60  W', 60],
  ['60W', '6 0W', 60],
  ['60W', '60\tW', 60],
  ['60W', '60\u00a0W', 60],
  ['60W', '60 w', 60],
  ['60W', '+60 W', 60],
  ['160W', '60 W', 60],
  ['60W', '60 W', 61],
  ['60Watts', '60 W', 60],
  ['60J', '60 J', 60],
  ['Rated 60W', 'Rated  60 W', 60],
])('refuses %s quoted as %s with value %s', (text, quote, value) => {
  expect(checkLabel(text, { ...blank, watts: { value, quote } }).refused).toEqual(['watts']);
});

it('does not take a voltage from a range or from the watts', () => {
  const text = 'Model 2200W 220-240V';
  for (const volts of [{ value: 220, quote: '2200W' }, { value: 240, quote: '240 V' }]) {
    expect(checkLabel(text, { ...blank, watts: { value: 2200, quote: '2200W' }, volts }).refused)
      .toEqual(['volts']);
  }
});

it('keeps an unanswered label with two watt ratings blank', () => {
  expect(checkLabel('Fan 45 W. Lamp 9 W.', blank)).toEqual({ facts: blank, refused: [], flag: null });
});

it('keeps the quote check strict for bills and rates', () => {
  expect(exactQuote('Total 60kWh', '60 kWh')).toBe(false);
  expect(quotesNumber('Total 60kWh', { value: 60, quote: '60 kWh' })).toBe(false);
});
