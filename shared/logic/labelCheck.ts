import domain from '../schemas/domain_enums.json';

export interface Quoted<T> {
  value: T;
  quote: string;
}

export function exactQuote(text: string, quote: string): boolean {
  return quote.trim() !== '' && text.includes(quote);
}

export function quotesNumber(text: string, fact: Quoted<number>): boolean {
  if (!Number.isFinite(fact.value) || !exactQuote(text, fact.quote)) return false;
  // Find whole numbers in the source. A quote cannot crop the digits of a longer number.
  const numbers = [...text.matchAll(/[+-]?(?:(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)/g)]
    .filter(([number]) => Number(number.replaceAll(',', '')) === fact.value);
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
