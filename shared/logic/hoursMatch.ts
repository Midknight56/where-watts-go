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

// Words that say a thing never stops. "All night" is not one: it names no number of hours, so the person says.
const ALL_DAY = /\b(?:all day(?: long)?|all the time|always on|always plugged in|a?round the clock|day and night|non[- ]?stop)\b|\b24\s*\/\s*7(?![\d/])/giu;
// The same words about some days or some times only, or turned round, say nothing about every day.
const NOT_DAILY = /\b(?:not|never|no|sometimes|some days|when|while|weekends?|weekdays?|(?:mon|tues|wednes|thurs|fri|satur|sun)days?)\b|n['’]t\b/iu;

const called = (name: string) =>
  new RegExp(`(?<![\\p{L}\\p{N}])${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}s?(?![\\p{L}\\p{N}])`, 'giu');

/**
 * A thing the line says runs all day is 24 hours, whatever the model read for it. Only the part of the line that says
 * so counts, and a part that states a number keeps the model's reading.
 */
export function allDayHours(line: string, names: readonly string[], items: readonly HoursItem[]): HoursItem[] {
  // Longest first, so "Bedroom TV" is not also read as "TV".
  const candidates = [...new Set([...names, ...items.map(item => item.thing_name)])]
    .filter(name => name.trim()).sort((a, b) => b.length - a.length);
  const stated = (part: string) =>
    /\d/.test(candidates.reduce((rest, name) => rest.replace(called(name), ' '), part.replace(ALL_DAY, ' ')));
  const allDay = new Set<string>();
  for (const clause of line.split(/[,;\n]|\.(?!\d)|\bbut\b/iu)) {
    for (let part of stated(clause) ? clause.split(/\band\b(?!\s+night\b)/iu) : [clause]) {
      if (!part.match(ALL_DAY) || NOT_DAILY.test(part) || stated(part)) continue;
      for (const name of candidates) {
        if (!part.match(called(name))) continue;
        allDay.add(name.toLowerCase());
        part = part.replace(called(name), ' ');
      }
    }
  }
  const out = items.map(item => allDay.has(item.thing_name.toLowerCase()) ? { ...item, hours_per_day: 24 } : { ...item });
  const read = new Set(out.map(item => item.thing_name.toLowerCase()));
  for (const name of names) {
    if (allDay.has(name.toLowerCase()) && !read.has(name.toLowerCase())) out.push({ thing_name: name, hours_per_day: 24 });
  }
  return out;
}

/** The listed things the line names that got no hours, so the screen can ask for them. */
export function unreadThings(line: string, names: readonly string[], items: readonly HoursItem[]): string[] {
  const listed = new Set(names.map(name => name.toLowerCase()));
  const read = items.map(item => item.thing_name.toLowerCase());
  const unread = new Set<string>();
  let rest = line;
  // Longest first, so "Bedroom TV" is not also taken for "TV".
  for (const name of [...new Set(names)].filter(name => name.trim()).sort((a, b) => b.length - a.length)) {
    if (!rest.match(called(name))) continue;
    rest = rest.replace(called(name), ' ');
    // Read under its own name, or under a longer typed name that is none of the things ("ceiling fan").
    if (!read.some(typed => typed === name.toLowerCase() || !listed.has(typed) && typed.match(called(name)))) unread.add(name);
  }
  return [...new Set(names)].filter(name => unread.has(name));
}

export function cloudHoursBody(input: { line: string; thing_names: readonly string[] }) {
  return { line: input.line, thing_names: [...input.thing_names] };
}
