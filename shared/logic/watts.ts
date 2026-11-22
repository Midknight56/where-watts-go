import strings from '../tables/strings.domain.en.json';

export interface ThingUse {
  watts: number | null;
  volts: number | null;
  amps: number | null;
  kwh_per_year: number | null;
  hours_per_day: number;
  duty_percent: number;
}

export interface BillUse {
  period_start: string;
  period_end: string;
  kwh_billed: number;
  total_amount: number; // Integer cents.
}

export interface Reading {
  at: string;
  value: number;
}

export type ReadingKind = 'read' | 'estimated' | 'unknown';
type EnergySource = 'watts' | 'label_maximum' | 'kwh_per_year' | 'unknown';

function kwhForWatts(watts: number, hours: number, duty: number): number {
  return watts * hours * duty / 100_000;
}

export function energyPerDay(thing: ThingUse): { source: EnergySource; watts: number | null; kwh: number | null } {
  const { watts, volts, amps, kwh_per_year, hours_per_day, duty_percent } = thing;
  if (watts !== null) return { source: 'watts', watts, kwh: kwhForWatts(watts, hours_per_day, duty_percent) };
  if (volts !== null && amps !== null) {
    const maximum = volts * amps;
    return { source: 'label_maximum', watts: maximum, kwh: kwhForWatts(maximum, hours_per_day, duty_percent) };
  }
  if (kwh_per_year !== null) return { source: 'kwh_per_year', watts: null, kwh: kwh_per_year / 365 };
  return { source: 'unknown', watts: null, kwh: null };
}

const dayMs = 86_400_000;

export function isCalendarDate(date: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return false;
  const time = Date.parse(date);
  return Number.isFinite(time) && new Date(time).toISOString().slice(0, 10) === date;
}

export function periodDays(start: string, end: string): number | null {
  if (!isCalendarDate(start) || !isCalendarDate(end) || start >= end) return null;
  return (Date.parse(end) - Date.parse(start)) / dayMs;
}

interface AllInRate {
  total_cents: number;
  kwh: number;
}

// Keep the rate and cost as ratios so no cents are rounded before display.
export interface BillCost extends AllInRate {
  share_kwh: number;
}

export function allInRate(bill: Pick<BillUse, 'total_amount' | 'kwh_billed'>): AllInRate | null {
  if (bill.kwh_billed <= 0) return null;
  return { total_cents: bill.total_amount, kwh: bill.kwh_billed };
}

export function formatWholeCost(cost: BillCost, currency: string, locale = 'en-US'): string {
  const amount = (cost.total_cents / 100) * (cost.share_kwh / cost.kwh);
  return new Intl.NumberFormat(locale, {
    style: 'currency', currency, maximumFractionDigits: 0, minimumFractionDigits: 0,
  }).format(amount);
}

export function formatBillShare(cost: BillCost, currency: string, locale = 'en-US'): string {
  const share = formatWholeCost(cost, currency, locale);
  const total = formatWholeCost({ ...cost, share_kwh: cost.kwh }, currency, locale);
  return strings.bill_share.replace('{share}', share).replace('{total}', total);
}

interface Slice {
  name: string;
  kwh: number;
  cost: BillCost | null;
}

export interface BillSplit {
  state: 'no_bill' | 'under' | 'exact' | 'over';
  explained_kwh: number;
  billed_kwh: number | null;
  unexplained_kwh: number | null;
  message_key: 'split_over' | null;
  slices: Slice[];
}

export function splitBill(things: Array<ThingUse & { name: string }>, bill: BillUse | null): BillSplit {
  const days = bill ? periodDays(bill.period_start, bill.period_end) : 1;
  if (days === null) throw new RangeError('Invalid bill period');
  const rate = bill && allInRate(bill);
  const slices: Slice[] = [];
  for (const thing of things) {
    const daily = energyPerDay(thing).kwh;
    if (daily === null) continue;
    const kwh = daily * days;
    slices.push({ name: thing.name, kwh, cost: rate && { ...rate, share_kwh: kwh } });
  }
  const explained_kwh = slices.reduce((total, slice) => total + slice.kwh, 0);
  const billed_kwh = bill?.kwh_billed ?? null;
  const difference = billed_kwh === null ? 0 : billed_kwh - explained_kwh;
  // Ignore only floating point noise from the sum, not a real difference in use.
  const tolerance = Number.EPSILON * Math.max(explained_kwh, billed_kwh ?? 0) * Math.max(1, slices.length);
  const over = difference < -tolerance;
  const under = difference > tolerance;
  return {
    state: bill === null ? 'no_bill' : over ? 'over' : under ? 'under' : 'exact',
    explained_kwh, billed_kwh, unexplained_kwh: under ? difference : null,
    message_key: over ? 'split_over' : null, slices,
  };
}

const kwhNumber = (kwh: number, locale: string) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2 }).format(kwh);

/** The line under the S08 bar: what the list explains (under) or adds up to (over). Null without a bill or when exact. */
export function splitLine(split: BillSplit, _currency: string, locale = 'en-US'): string | null {
  if (split.billed_kwh === null) return null;
  const listed = kwhNumber(split.explained_kwh, locale);
  const billed = kwhNumber(split.billed_kwh, locale);
  if (split.state === 'over') return strings.split_over.replace('{listed}', listed).replace('{billed}', billed);
  if (split.state === 'under') return strings.split_explains.replace('{explained}', listed).replace('{billed}', billed);
  return null;
}

/** One S08 row: energy, then its cost. Over the bill the cost is "about" because the list is larger than the bill. */
export function sliceLine(split: BillSplit, slice: Slice, currency: string, locale = 'en-US'): string {
  const energy = strings.energy_kwh.replace('{kwh}', kwhNumber(slice.kwh, locale));
  if (!slice.cost) return energy;
  const cost = split.state === 'over'
    ? strings.bill_share_over.replace('{share}', formatWholeCost(slice.cost, currency, locale))
    : formatBillShare(slice.cost, currency, locale);
  return `${energy} · ${cost}`;
}

export type Savings = { kwh: number; cost: BillCost | null; hours: number; hours_now: number };

// The caller supplies the month length and current bill rate, when available.
export function savings(
  thing: ThingUse, change: { kind: 'one_hour_less' } | { kind: 'lower_watts'; watts: number },
  days: number, rate: AllInRate | null,
): Savings | null {
  const current = energyPerDay(thing);
  if (current.watts === null || !Number.isSafeInteger(days) || days <= 0) return null;
  const hours = change.kind === 'one_hour_less' ? Math.max(0, thing.hours_per_day - 1) : thing.hours_per_day;
  const watts = change.kind === 'lower_watts' ? change.watts : current.watts;
  if (!Number.isFinite(watts) || watts <= 0 || watts > current.watts) return null;
  const dailySaved = change.kind === 'one_hour_less'
    ? kwhForWatts(watts, thing.hours_per_day - hours, thing.duty_percent)
    : kwhForWatts(current.watts - watts, hours, thing.duty_percent);
  const kwh = dailySaved * days;
  return { kwh, cost: rate && { ...rate, share_kwh: kwh }, hours, hours_now: thing.hours_per_day };
}

export type MeterUse =
  | { ok: true; kwh: number | null; per_day: number | null; flag: 'check the reading' | null }
  | { ok: false; reason: 'lower' | 'date' | 'value' };

export function meterUse(reading: Reading, last: Reading | null): MeterUse {
  if (!Number.isFinite(reading.value) || reading.value < 0) return { ok: false, reason: 'value' };
  const date = reading.at.slice(0, 10);
  if (!isCalendarDate(date)) return { ok: false, reason: 'date' };
  if (!last) return { ok: true, kwh: null, per_day: null, flag: null };
  if (reading.value < last.value) return { ok: false, reason: 'lower' };
  const days = periodDays(last.at.slice(0, 10), date);
  if (days === null) return { ok: false, reason: 'date' };
  const kwh = reading.value - last.value;
  const per_day = kwh / days;
  return { ok: true, kwh, per_day, flag: per_day > 200 ? 'check the reading' : null };
}

export function checkEstimatedBill(
  bill: Pick<BillUse, 'period_end'> & { reading_kind: ReadingKind; curr_reading: number | null },
  reading: Reading | null,
) {
  const stated = bill.reading_kind === 'estimated';
  const current = bill.curr_reading;
  let differs = false;
  if (reading !== null && reading.at.slice(0, 10) === bill.period_end && current !== null) {
    const margin = current * 0.02;
    differs = reading.value < current - margin || reading.value > current + margin;
  }
  return { estimated: stated || differs, stated, differs };
}
