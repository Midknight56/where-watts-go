import { exactQuote, quotesNumber, spaceNumbers, type Quoted } from './labelCheck';
import { isCalendarDate, type BillSplit, type BillUse, type ReadingKind } from './watts';
import deviceReads from '../rules/device-reads.json';

export interface BillAnswer {
  period_start: Quoted<string> | null;
  period_end: Quoted<string> | null;
  kwh_billed: Quoted<number> | null;
  total_amount: Quoted<number> | null;
  fixed_charges: Quoted<number> | null;
  reading_kind: Quoted<ReadingKind> | null;
  prev_reading: Quoted<number> | null;
  curr_reading: Quoted<number> | null;
}

interface BillFields extends BillUse {
  fixed_charges: number | null; // Integer cents.
  reading_kind: ReadingKind;
  prev_reading: number | null;
  curr_reading: number | null;
  quotes: Partial<Record<keyof BillAnswer, string>>;
}

const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const nonPeriodDate = new RegExp(deviceReads.nonPeriodDate, 'iu');
const otherService = new RegExp(deviceReads.otherService, 'iu');

/** Prepare a written bill value for the unit reader. The original quote still has to pass the source check. */
export function billNumberWords(words: string, money: boolean, quote = ''): string {
  let value = words.trim();
  if (money) {
    value = value.replace(/^([+-]?)(?:CA|US|C)(?=\$)/i, '$1');
    value = value.replace(/^([+-]?\$?[+-]?\d+),(\d{2})(?!\d|[.,]\d)/, '$1.$2');
  }
  const group = /^[+-]?\$?[+-]?(\d{1,3}(?:[ \u00a0\u202f]\d{3})+(?:\.\d+)?)(?!\d|[.,]\d)/.exec(value)?.[1];
  if (group && [value, quote].some(text => spaceNumbers(text).some(([number]) => number.replace(/^[+-]/, '') === group))) {
    value = value.replace(group, group.replace(/[ \u00a0\u202f]/g, ''));
  }
  return value;
}

function quotedDate(text: string, fact: Quoted<string>): boolean {
  if (!isCalendarDate(fact.value) || !exactQuote(text, fact.quote)) return false;
  const [year, month, day] = fact.value.split('-').map(Number);
  const quote = fact.quote.toLowerCase();
  for (const [, a, b, c] of quote.matchAll(/\b(\d{1,4})[./-](\d{1,2})[./-](\d{1,4})\b/g)) {
    if (a.length === 4 && +a === year && +b === month && +c === day) return true;
    if ((c.length === 4 && +c === year || c.length === 2 && +c === year % 100)
        && (+a === month && +b === day || +a === day && +b === month)) return true;
  }
  const name = `${months[month - 1]}[a-z]*`;
  const d = `0?${day}(?:st|nd|rd|th)?`;
  return new RegExp(`\\b(?:${name}\\s+${d}|${d}\\s+${name})[ ,]+${year}\\b`).test(quote)
    || datedByRange(text, fact.quote, year, month, day);
}

// A bill often writes the year once for the whole period: "Oct 1 to Oct 31, 2026", "1 Oct - 31 Oct 2026".
const MONTH = `(?:${months.join('|')})[a-z]*\\.?`;
const DAY = '\\d{1,2}(?:st|nd|rd|th)?';
const TO = '\\s*(?:-|–|—|\\bto\\b|\\bthrough\\b|\\bthru\\b|\\buntil\\b)\\s*';
const YEAR = '(?:,\\s*|\\s+)';
const ranges = [
  // The month first. The end may leave its month out: "October 1 to 31, 2026".
  `\\b(${MONTH}\\s+${DAY})(?:${YEAR}(\\d{4}))?${TO}((?:${MONTH}\\s+)?${DAY})${YEAR}(\\d{4})\\b`,
  // The day first. The start may leave its month out: "1 to 31 October 2026".
  `\\b(${DAY}(?:\\s+${MONTH})?)(?:${YEAR}(\\d{4}))?${TO}(${DAY}\\s+${MONTH})${YEAR}(\\d{4})\\b`,
];

/**
 * True when the source states this date as one end of a written range and the quote holds that end's own words. The
 * year comes from the range: a start after the end belongs to the year before (Dec 15 to Jan 14, 2027).
 */
function datedByRange(text: string, quote: string, year: number, month: number, day: number): boolean {
  const monthOf = (words: string) => months.findIndex((m) => new RegExp(`\\b${m}`, 'i').test(words)) + 1;
  const dayOf = (words: string) => Number(/\d{1,2}/.exec(words)![0]);
  const covered = (from: number, to: number) => {
    for (let at = text.indexOf(quote); at !== -1; at = text.indexOf(quote, at + 1)) {
      if (at <= from && at + quote.length >= to) return true;
    }
    return false;
  };
  return ranges.some((pattern) => [...text.matchAll(new RegExp(pattern, 'gi'))].some((found) => {
    const [all, first, firstYear, last, lastYear] = found;
    const startMonth = monthOf(first) || monthOf(last);
    const endMonth = monthOf(last) || monthOf(first);
    const endYear = Number(lastYear);
    const startYear = firstYear ? Number(firstYear)
      : startMonth * 100 + dayOf(first) <= endMonth * 100 + dayOf(last) ? endYear : endYear - 1;
    const startAt = found.index!;
    const endAt = startAt + all.lastIndexOf(last, all.length - lastYear.length - 1);
    return (startYear === year && startMonth === month && dayOf(first) === day && covered(startAt, startAt + first.length))
      || (endYear === year && endMonth === month && dayOf(last) === day && covered(endAt, endAt + last.length));
  }));
}

/** Can the bill's named range establish the year and order of this numeric date? */
export function billRangeHasDate(text: string, date: string): boolean {
  if (!isCalendarDate(date)) return false;
  const [year, month, day] = date.split('-').map(Number);
  return datedByRange(text, text, year, month, day);
}

/** The source's own words for a quote that differs from them only in capital letters. */
function asWritten(text: string, quote: string): string {
  if (text.includes(quote)) return quote;
  const lower = text.toLowerCase();
  const at = lower.length === text.length ? lower.indexOf(quote.toLowerCase()) : -1;
  return at === -1 ? quote : text.slice(at, at + quote.length);
}

// Convert the copied major amount to cents by its decimal places, with no rounding.
function toCents(value: number): number | null {
  const parts = /^(\d+)(?:\.(\d{1,2}))?$/.exec(String(Math.abs(value)));
  if (!parts) return null;
  const cents = Number(parts[1]) * 100 + Number((parts[2] ?? '').padEnd(2, '0'));
  return Number.isSafeInteger(cents) ? (value < 0 ? -cents : cents) : null;
}

export function checkBill(text: string, answer: BillAnswer, onDevice = false) {
  const quotes: BillFields['quotes'] = {};
  const refused: Array<keyof BillAnswer> = [];

  function read<K extends keyof BillAnswer, V, T>(
    field: K, fact: Quoted<V> | null, check: (text: string, fact: Quoted<V>) => boolean,
    convert: (value: V) => T | null,
  ): T | null {
    if (!fact) return null;
    const said = { ...fact, quote: asWritten(text, fact.quote) };
    const value = check(text, said) ? convert(said.value) : null;
    if (value === null) refused.push(field);
    else quotes[field] = said.quote;
    return value;
  }

  const keep = <T>(value: T) => value;
  const nonnegative = (value: number) => value >= 0 ? value : null;
  const periodDate = (source: string, fact: Quoted<string>) =>
    !(onDevice && nonPeriodDate.test(fact.quote)) && quotedDate(source, fact);
  const money = (source: string, fact: Quoted<number>) => quotesNumber(source, fact, true);
  const fixedCharge = (source: string, fact: Quoted<number>) =>
    !(onDevice && otherService.test(fact.quote)) && money(source, fact);
  const period_start = read('period_start', answer.period_start, periodDate, keep);
  const period_end = read('period_end', answer.period_end, periodDate, keep);
  const kwh_billed = read('kwh_billed', answer.kwh_billed, quotesNumber, nonnegative);
  const total_amount = read('total_amount', answer.total_amount, money, toCents);
  const fixed_charges = read('fixed_charges', answer.fixed_charges, fixedCharge, toCents);
  const reading_kind = read('reading_kind', answer.reading_kind,
    (source, fact) => exactQuote(source, fact.quote), keep) ?? 'unknown';
  const prev_reading = read('prev_reading', answer.prev_reading, quotesNumber, nonnegative);
  const curr_reading = read('curr_reading', answer.curr_reading, quotesNumber, nonnegative);

  const found = { period_start, period_end, kwh_billed, total_amount, fixed_charges, reading_kind, prev_reading,
    curr_reading, quotes };
  // A refused read still gives every field that passed; a pair that disagrees is blank, for the person to fill.
  function failed(reason: 'fields' | 'period' | 'reading_order', ...blank: Array<keyof BillAnswer>) {
    const partial: PartialBill = { ...found, quotes: { ...quotes } };
    for (const field of blank) {
      Object.assign(partial, { [field]: null });
      delete partial.quotes[field];
    }
    return { ok: false, reason, refused, partial } as const;
  }

  if (period_start === null || period_end === null || kwh_billed === null || total_amount === null) return failed('fields');
  if (period_end <= period_start) return failed('period', 'period_start', 'period_end');
  let flag: 'bill_kwh_mismatch' | null = null;
  if (prev_reading !== null && curr_reading !== null) {
    if (curr_reading < prev_reading) return failed('reading_order', 'prev_reading', 'curr_reading');
    const tolerance = Math.max(curr_reading, kwh_billed) * Number.EPSILON;
    if (Math.abs(curr_reading - prev_reading - kwh_billed) > tolerance) flag = 'bill_kwh_mismatch';
  }
  const bill: BillFields = { ...found, period_start, period_end, kwh_billed, total_amount };
  return { ok: true, bill, refused, flag } as const;
}

/** What a refused read still gives: any of the four needed fields may be blank. */
export type PartialBill = { [K in keyof BillFields]: K extends keyof BillUse ? BillFields[K] | null : BillFields[K] };

interface BillLocalDetails {
  account_number?: string;
  customer_name?: string;
  service_address?: string;
}

/** Keep the local bill inputs out of the record, including known details inside a long quote. */
export function billSyncRecord(id: string, bill: BillFields & BillLocalDetails, split: BillSplit | null) {
  const { period_start, period_end, kwh_billed, total_amount, fixed_charges, reading_kind, prev_reading, curr_reading } = bill;
  const fields = { period_start, period_end, kwh_billed, total_amount, fixed_charges, reading_kind, prev_reading, curr_reading };
  const quotes: BillFields['quotes'] = {};
  const localDetails = [bill.account_number, bill.customer_name, bill.service_address]
    .flatMap(value => value?.trim() ? [value.trim().toLowerCase()] : []);
  const fieldNames = Object.keys(fields) as Array<keyof BillAnswer>;
  for (const field of fieldNames) {
    const quote = bill.quotes[field];
    if (quote !== undefined && !localDetails.some(value => quote.toLowerCase().includes(value))) quotes[field] = quote;
  }
  return { id, ...fields, quotes, split };
}
