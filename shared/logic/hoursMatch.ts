export interface HoursItem {
  thing_name: string;
  hours_per_day: number;
}

export function matchHours(items: readonly HoursItem[], names: readonly string[]) {
  const known = new Set(names);
  const matched: HoursItem[] = [];
  const pick: HoursItem[] = [];
  const refused: HoursItem[] = [];
  for (const item of items) {
    const { thing_name, hours_per_day } = item;
    const row = { thing_name, hours_per_day };
    if (!Number.isFinite(hours_per_day) || hours_per_day < 0 || hours_per_day > 24) refused.push(row);
    else if (known.has(thing_name)) matched.push(row);
    else pick.push(row);
  }
  return { matched, pick, refused };
}

export function cloudHoursBody(input: { line: string; thing_names: readonly string[] }) {
  return { line: input.line, thing_names: [...input.thing_names] };
}
