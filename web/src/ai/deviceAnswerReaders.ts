import { date, number, type CallInput, type LeftOut } from '@kit';
import { billNumberWords, billRangeHasDate } from '@shared/logic/billCheck';
import { isAllDayWords, readWrittenHours, type HoursItem } from '@shared/logic/hoursMatch';
import billPrompt from '@shared/prompts/f4_bill.txt?raw';
import { plainName } from './modelWords';

const labelUnits = {
  '/watts/value': ['W', 'watt', 'watts'],
  '/volts/value': ['V', 'volt', 'volts'],
  '/amps/value': ['A', 'amp', 'amps', 'ampere', 'amperes'],
  '/kwh_per_year/value': ['kWh', 'kWh/year', 'kWh/yr', 'kWh per year'],
};
const billUnits = {
  '/kwh_billed/value': ['kWh', 'kilowatt hour', 'kilowatt hours', 'kilowatt-hour', 'kilowatt-hours'],
  '/prev_reading/value': ['kWh'],
  '/curr_reading/value': ['kWh'],
  '/total_amount/value': ['$'],
  '/fixed_charges/value': ['$'],
};
const hoursUnits = ['h', 'hr', 'hrs', 'hour', 'hours', 'h/day', 'hr/day', 'hrs/day', 'hour/day', 'hours/day', 'hours per day'];
const billPrefix = billPrompt.trim().split('{text}')[0]!;

function unitsAt(units: Record<string, string[]>, path: string): string[] | undefined {
  return Object.hasOwn(units, path) ? units[path] : undefined;
}

export function readLabelValue(path: string, text: string) {
  const units = unitsAt(labelUnits, path);
  if (units) return number(text, units);
}

// Only a written number of hours is read. A clock window ("10PM-6AM") is left for the person: working the hours out
// would give a number the model never wrote.
export function readHoursValue(path: string, text: string) {
  if (/^\/items\/\d+\/hours_per_day$/.test(path)) return number(text, hoursUnits);
}

export function readHoursWithSource(path: string, text: string, answer: unknown, line: string, names: string[]) {
  const hours = readHoursValue(path, text);
  const item = /^\/items\/(\d+)\/hours_per_day$/.exec(path);
  if (hours !== undefined || !item) return hours;
  const items = (answer as { items?: unknown } | null)?.items;
  if (!Array.isArray(items)) return;
  const name = items[Number(item[1])]?.thing_name;
  if (typeof name !== 'string') return;
  const mentioned = items.map(row => row?.thing_name).filter((value): value is string => typeof value === 'string');
  return readWrittenHours(text, line, plainName(name), [...names, ...mentioned].map(plainName));
}

export const billDatePath = (path: string) => /^\/period_(start|end)\/value$/.test(path);

function dateWords(text: string) {
  return text.trim().replace(/^(\d{1,2})\s+(\d{1,2}),?\s+(\d{4})$/, '$1-$2-$3');
}

export function billDateValue(text: string, source: string) {
  const written = dateWords(text);
  const direct = date(written, source);
  if (direct) return direct;
  // A named bill period can give its year once. Test both orders against that same source rule.
  const last = /^(\d{1,2})([/.-])(\d{1,2})\2(\d{4})$/.exec(written);
  const first = /^(\d{4})([/.-])(\d{1,2})\2(\d{1,2})$/.exec(written);
  const parts = last ? [last[4], last[1], last[3]] : first ? [first[1], first[3], first[4]] : [];
  if (parts.length === 0) return;
  const [year, a, b] = parts;
  const one = a!.padStart(2, '0'), two = b!.padStart(2, '0');
  const variants = new Set([`${year}-${one}-${two}`, `${year}-${two}-${one}`]);
  const matches = [...variants].filter(value => billRangeHasDate(source, value));
  if (matches.length === 1) return matches[0];
}

export function readBillValue(path: string, text: string, input: CallInput) {
  if (billDatePath(path)) {
    const source = !input.attachments?.length && input.prompt.startsWith(billPrefix)
      ? input.prompt.slice(billPrefix.length) : '';
    return billDateValue(text, source);
  }
}

export function readBillNumber(path: string, text: string, quote?: string) {
  const units = unitsAt(billUnits, path);
  if (units) return number(billNumberWords(text, units.includes('$'), quote), units);
}

export function omittedFields<T extends object>(omissions: LeftOut[] | undefined, fields: T) {
  return (omissions ?? []).flatMap(({ path }) => {
    const key = path.slice(1);
    return Object.hasOwn(fields, key) ? [key as Extract<keyof T, string>] : [];
  });
}

export function omittedHours(omissions: LeftOut[] | undefined, saidAllDay: readonly HoursItem[]) {
  return (omissions ?? []).flatMap(({ path, raw }) => {
    const item = /^\/items\/(\d+)$/.exec(path);
    if (!item) return [];
    const row = raw as Partial<Record<keyof HoursItem, unknown>> | null;
    const name = typeof row?.thing_name === 'string' ? plainName(row.thing_name) : '';
    // The existing source check can read 24 hours itself when the same thing is said to run all day.
    if (typeof row?.hours_per_day === 'string' && isAllDayWords(row.hours_per_day) &&
      saidAllDay.some(value => value.thing_name.toLowerCase() === name.toLowerCase())) return [];
    return [{ name, number: Number(item[1]) + 1 }];
  });
}
