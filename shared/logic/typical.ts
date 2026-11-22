import typical from '../rules/typical.json';
import strings from '../tables/strings.domain.en.json';

export interface TypicalRow {
  id: string;
  name: string;
  watts: number;
  hours_per_month_min: number | null;
  hours_per_month_max: number | null;
  hours_per_day: number | null;
  duty_percent: null;
  source: string;
  quote: string;
}

/** The fields a thing takes from a typical row. The person still sets hours, duty, side and time. */
export interface TypicalPick {
  name: string;
  watts: number;
  volts: null;
  amps: null;
  kwh_per_year: null;
  quotes: { watts: string };
  source: 'typical';
  hours_per_day: number | null;
  hours_per_month: { min: number; max: number } | null;
}

const rows = typical.rows as TypicalRow[];

export function typicalRows(): TypicalRow[] {
  return [...rows].sort((a, b) => a.name.localeCompare(b.name, 'en'));
}

export function pickTypical(id: string): TypicalPick | null {
  const row = rows.find(r => r.id === id);
  if (!row) return null;
  const monthly = row.hours_per_month_min !== null && row.hours_per_month_max !== null
    ? { min: row.hours_per_month_min, max: row.hours_per_month_max }
    : null;
  return {
    name: row.name, watts: row.watts, volts: null, amps: null, kwh_per_year: null,
    quotes: { watts: row.quote }, source: 'typical', hours_per_day: row.hours_per_day, hours_per_month: monthly,
  };
}

interface TypicalSource { short_name: string }
const sources = typical.sources as Record<string, TypicalSource>;
const fill = (text: string, values: Record<string, string>) =>
  text.replace(/\{(\w+)\}/g, (mark, name: string) => values[name] ?? mark);

/** The one line at the top of the S04 list: "Typical values from the U.S. Department of Energy". */
export function typicalHeader(): string {
  return fill(strings.typical_from, { source: sources[typical.main_source].short_name });
}

export interface TypicalCard { name: string; watts: string; hours: string | null; source: string | null }

/** One S04 card. The source line shows only when the row is not from the main source. */
export function typicalCard(id: string): TypicalCard | null {
  const row = rows.find(r => r.id === id);
  if (!row) return null;
  const hours = row.hours_per_day !== null
    ? fill(strings.typical_hours_day, { hours: String(row.hours_per_day) })
    : row.hours_per_month_min !== null && row.hours_per_month_max !== null
      ? fill(strings.typical_hours, { min: String(row.hours_per_month_min), max: String(row.hours_per_month_max) })
      : null;
  const source = row.source === typical.main_source ? null : fill(strings.typical_row_source, { source: sources[row.source].short_name });
  return { name: row.name, watts: fill(strings.watts_value, { value: String(row.watts) }), hours, source };
}
