import domain from '../schemas/domain_enums.json';

export interface Quoted<T> {
  value: T;
  quote: string;
}

export function exactQuote(text: string, quote: string): boolean {
  return quote.trim() !== '' && text.includes(quote);
}

const ordinaryNumber = /[+-]?(?:(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)/g;
const moneyNumber = new RegExp(
  `(?<![\\d.,])[+-]?\\d+,\\d{2}(?!\\d|[.,]\\d)|${ordinaryNumber.source}`, 'g',
);
const spaceNumber = /(?<![\d.,])[+-]?\d{1,3}(?:[ \u00a0\u202f]\d{3})+(?:\.\d+)?(?!\d|[.,]\d)/g;
const readingLabel = /(?:\p{Sc}|\b(?:total(?:[ \t]+(?:kwh|amount|due))?|amount(?:[ \t]+due)?|balance(?:[ \t]+due)?|montant|fixed[ \t]+charges|(?:previous|current)[ \t]+reading|kwh|watts|volts|amps))[ \t]*:?[ \t]*$/iu;
const currencyAfter = /^[ \t\u00a0\u202f]*\p{Sc}/u;
const unspace = (words: string) => words.replace(/[ \u00a0\u202f]/g, '');

export function spaceNumbers(text: string) {
  return [...text.matchAll(spaceNumber)].filter(match =>
    readingLabel.test(text.slice(0, match.index)) || currencyAfter.test(text.slice(match.index + match[0].length)));
}

export function quotesNumber(text: string, fact: Quoted<number>, money = false): boolean {
  if (!Number.isFinite(fact.value) || !exactQuote(text, fact.quote)) return false;
  // Find whole numbers in the source. A quote cannot crop the digits of a longer number.
  const grouped = spaceNumbers(text);
  const ordinary = [...text.matchAll(money ? moneyNumber : ordinaryNumber)].filter(match =>
    !grouped.some(group => match.index >= group.index && match.index < group.index + group[0].length));
  const numbers = [...grouped, ...ordinary].filter(([number]) =>
    Number(money && /^[+-]?\d+,\d{2}$/.test(number) ? number.replace(',', '.') : unspace(number).replaceAll(',', ''))
      === fact.value);
  for (let start = text.indexOf(fact.quote); start !== -1; start = text.indexOf(fact.quote, start + 1)) {
    const end = start + fact.quote.length;
    if (numbers.some(match => match.index >= start && match.index + match[0].length <= end)) return true;
  }
  return false;
}

const fields = ['watts', 'volts', 'amps', 'kwh_per_year'] as const;
type LabelField = typeof fields[number];
export type LabelAnswer = Record<LabelField, Quoted<number> | null>;

export function checkLabel(text: string, answer: LabelAnswer) {
  const facts = { watts: null, volts: null, amps: null, kwh_per_year: null } as LabelAnswer;
  const refused: LabelField[] = [];
  const limits = domain.$defs.watts;
  for (const field of fields) {
    const fact = answer[field];
    if (!fact) continue;
    const inRange = field === 'watts'
      ? fact.value >= limits.minimum && fact.value <= limits.maximum
      : fact.value >= 0 && (field === 'kwh_per_year' || fact.value > 0);
    if (inRange && quotesNumber(text, fact)) facts[field] = fact;
    else refused.push(field);
  }

  const { watts, volts, amps } = facts;
  const maximum = volts && amps ? volts.value * amps.value : null;
  const mismatch = watts && maximum !== null && (!Number.isFinite(maximum)
    || Math.abs(watts.value - maximum) > maximum * (0.15 + Number.EPSILON));
  const flag = mismatch ? 'check the label' as const : null;
  return { facts, refused, flag };
}

export function checkLabelText(answer: { text: string }, confirmed: boolean): string | null {
  return confirmed && answer.text.trim() !== '' ? answer.text : null;
}

export function cloudLabelPhotoBody(input: { image: string }, consent: boolean) {
  return consent === true && input.image.trim() !== '' ? { image: input.image } : null;
}

export function cloudLabelTextBody(input: { text: string }) {
  return { text: input.text };
}
