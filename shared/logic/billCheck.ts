import { exactQuote, quotesNumber, type Quoted } from './labelCheck';
import { isCalendarDate, type BillSplit, type BillUse, type ReadingKind } from './watts';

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
  return new RegExp(`\\b(?:${name}\\s+${d}|${d}\\s+${name})[ ,]+${year}\\b`).test(quote);
}

// Convert the copied major amount to cents by its decimal places, with no rounding.
function toCents(value: number): number | null {
  const parts = /^(\d+)(?:\.(\d{1,2}))?$/.exec(String(Math.abs(value)));
  if (!parts) return null;
  const cents = Number(parts[1]) * 100 + Number((parts[2] ?? '').padEnd(2, '0'));
  return Number.isSafeInteger(cents) ? (value < 0 ? -cents : cents) : null;
}

export function checkBill(text: string, answer: BillAnswer) {
  const quotes: BillFields['quotes'] = {};
  const refused: Array<keyof BillAnswer> = [];

  function read<K extends keyof BillAnswer, V, T>(
    field: K, fact: Quoted<V> | null, check: (text: string, fact: Quoted<V>) => boolean,
    convert: (value: V) => T | null,
  ): T | null {
    if (!fact) return null;
    const value = check(text, fact) ? convert(fact.value) : null;
    if (value === null) refused.push(field);
    else quotes[field] = fact.quote;
    return value;
  }

  const keep = <T>(value: T) => value;
  const nonnegative = (value: number) => value >= 0 ? value : null;
  const period_start = read('period_start', answer.period_start, quotedDate, keep);
  const period_end = read('period_end', answer.period_end, quotedDate, keep);
  const kwh_billed = read('kwh_billed', answer.kwh_billed, quotesNumber, nonnegative);
  const total_amount = read('total_amount', answer.total_amount, quotesNumber, toCents);
  const fixed_charges = read('fixed_charges', answer.fixed_charges, quotesNumber, toCents);
  const reading_kind = read('reading_kind', answer.reading_kind,
    (source, fact) => exactQuote(source, fact.quote), keep) ?? 'unknown';
  const prev_reading = read('prev_reading', answer.prev_reading, quotesNumber, nonnegative);
  const curr_reading = read('curr_reading', answer.curr_reading, quotesNumber, nonnegative);

  if (period_start === null || period_end === null || kwh_billed === null || total_amount === null) {
    return { ok: false, reason: 'fields', refused } as const;
  }
  if (period_end <= period_start) return { ok: false, reason: 'period', refused } as const;
  let flag: 'bill_kwh_mismatch' | null = null;
  if (prev_reading !== null && curr_reading !== null) {
    if (curr_reading < prev_reading) return { ok: false, reason: 'reading_order', refused } as const;
    const tolerance = Math.max(curr_reading, kwh_billed) * Number.EPSILON;
    if (Math.abs(curr_reading - prev_reading - kwh_billed) > tolerance) flag = 'bill_kwh_mismatch';
  }
  const bill: BillFields = {
    period_start, period_end, kwh_billed, total_amount, fixed_charges, reading_kind, prev_reading, curr_reading, quotes,
  };
  return { ok: true, bill, refused, flag } as const;
}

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
