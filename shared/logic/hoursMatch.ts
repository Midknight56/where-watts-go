import deviceReads from '../rules/device-reads.json';

export interface HoursItem {
  thing_name: string;
  hours_per_day: number;
}

export function uniqueHours(items: readonly HoursItem[], names: readonly string[]) {
  const groups = new Map<string, HoursItem[]>();
  for (const item of items) {
    const key = item.thing_name.toLowerCase();
    const group = groups.get(key);
    if (group) group.push(item);
    else groups.set(key, [item]);
  }
  const unique: HoursItem[] = [];
  const conflicts = new Set<string>();
  const refused: HoursItem[] = [];
  for (const [key, group] of groups) {
    const first = group[0]!;
    if (group.some(item => item.hours_per_day !== first.hours_per_day)) {
      conflicts.add(key);
      refused.push(...group);
    } else {
      unique.push(group.find(item => names.includes(item.thing_name)) ?? first);
    }
  }
  return { unique, conflicts, refused };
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

// Words that say a thing never stops.
const ALL_DAY = /\b(?:all day(?: long)?|all the time|always on|always plugged in|a?round the clock|day and night|non[- ]?stop)\b|\b24\s*\/\s*7(?![\d/])/giu;
const wholeAllDay = new RegExp(`^(?:${ALL_DAY.source})$`, 'iu');
export const isAllDayWords = (words: string) => wholeAllDay.test(words.trim());
// Words that say a thing runs through the night. They name no number of hours, so the person says.
const ALL_NIGHT = /\b(?:all night(?: long)?|over ?night|through the night)\b/giu;
// The all day words about some days or some times only, or turned round, say nothing about every day.
const NOT_DAILY = /\b(?:not|never|no|sometimes|some days|when|while|weekends?|weekdays?|(?:mon|tues|wednes|thurs|fri|satur|sun)days?)\b|n['’]t\b/iu;

const called = (name: string) =>
  new RegExp(`(?<![\\p{L}\\p{N}])${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}s?(?![\\p{L}\\p{N}])`, 'giu');

/** The things (lower case) named in a part of the line that [wanted] takes. A part that states a number is not asked. */
function thingsSaid(line: string, names: readonly string[], items: readonly HoursItem[], wanted: (part: string) => boolean) {
  // Longest first, so "Bedroom TV" is not also read as "TV".
  const candidates = [...new Set([...names, ...items.map(item => item.thing_name)])]
    .filter(name => name.trim()).sort((a, b) => b.length - a.length);
  const stated = (part: string) =>
    /\d/.test(candidates.reduce((rest, name) => rest.replace(called(name), ' '), part.replace(ALL_DAY, ' ')));
  const found = new Set<string>();
  for (const clause of line.split(/[,;\n]|\.(?!\d)|\bbut\b/iu)) {
    // A clause with a number, or with both day and night words, is read piece by piece.
    const mixed = stated(clause) || clause.match(ALL_DAY) && clause.match(ALL_NIGHT);
    for (let part of mixed ? clause.split(/\band\b(?!\s+night\b)/iu) : [clause]) {
      if (stated(part) || !wanted(part)) continue;
      for (const name of candidates) {
        if (!part.match(called(name))) continue;
        found.add(name.toLowerCase());
        part = part.replace(called(name), ' ');
      }
    }
  }
  return found;
}

const saidAllDay = (line: string, names: readonly string[], items: readonly HoursItem[]) =>
  thingsSaid(line, names, items, part => !!part.match(ALL_DAY) && !NOT_DAILY.test(part));

/**
 * A thing the line says runs all day is 24 hours, whatever the model read for it. Only the part of the line that says
 * so counts, and a part that states a number keeps the model's reading.
 */
export function allDayHours(line: string, names: readonly string[], items: readonly HoursItem[]): HoursItem[] {
  const allDay = saidAllDay(line, names, items);
  const out = items.map(item => allDay.has(item.thing_name.toLowerCase()) ? { ...item, hours_per_day: 24 } : { ...item });
  const read = new Set(out.map(item => item.thing_name.toLowerCase()));
  for (const name of names) {
    if (allDay.has(name.toLowerCase()) && !read.has(name.toLowerCase())) out.push({ thing_name: name, hours_per_day: 24 });
  }
  return out;
}

/**
 * The items whose hours the model can only have guessed: the line says the thing runs all night and gives no number.
 * A thing also said to run all day keeps its 24 hours.
 */
export function nightGuesses(line: string, names: readonly string[], items: readonly HoursItem[]): HoursItem[] {
  const night = thingsSaid(line, names, items, part => !!part.match(ALL_NIGHT) && !part.match(ALL_DAY));
  const allDay = saidAllDay(line, names, items);
  return items.filter(item => night.has(item.thing_name.toLowerCase()) && !allDay.has(item.thing_name.toLowerCase()));
}

const deviceRule = (pattern: string) => new RegExp(pattern, 'iu');
const frequency = deviceRule(deviceReads.frequency);
const duration = new RegExp(deviceReads.duration, 'giu');
const unused = deviceRule(deviceReads.unused);
const notUnused = deviceRule(deviceReads.notUnused);
const vaguePeriod = deviceRule(deviceReads.vaguePeriod);
const hoursName = (name: string) => name.toLowerCase().replace(/\ba\/c\b/gu, 'ac');

function hoursForms(names: readonly string[]) {
  const candidates = [...new Set(names.map(hoursName))].filter(name => name.trim());
  const forms = new Map<string, string | null>();
  for (const name of candidates) {
    const words = [...(name.match(/[\p{L}\p{N}]+/gu) ?? [])].filter(word => /\p{L}/u.test(word));
    const aliases = deviceReads.hoursAliases.filter(group => group.some(form => form === name || words.includes(form)));
    for (const form of [...words.filter(word => !/^(?:a|an|and|of|or|the)$/u.test(word)), ...aliases.flat()]) {
      // A word shared by several things cannot identify one of them by itself.
      forms.set(form, forms.has(form) && forms.get(form) !== name ? null : name);
    }
  }
  for (const name of candidates) forms.set(name, name);
  return forms;
}

/** Separate each thing's words so one appliance cannot supply evidence for another. */
function hoursPhrases(line: string, names: readonly string[]) {
  const phrases = new Map<string, string[]>();
  const forms = hoursForms(names);
  const candidates = [...forms.keys()].sort((a, b) => b.length - a.length);
  if (!candidates.length) return phrases;
  const mentions = new RegExp(candidates.map(name => called(name).source).join('|'), 'giu');
  for (const clause of hoursName(line).split(/(?<!\d),|,(?!\d)|[;\n!?]|[.](?!\d)|\bbut\b/gu)) {
    const found = [...clause.matchAll(mentions)];
    let start = 0;
    let group: string[] = [];
    function add(end: number) {
      const words = clause.slice(start, end).replace(mentions, ' ').replace(/\s+/gu, ' ').trim();
      for (const name of group) {
        if (!phrases.has(name)) phrases.set(name, []);
        phrases.get(name)!.push(words);
      }
      group = [];
    }
    for (const [index, mention] of found.entries()) {
      if (index > 0) {
        const before = found[index - 1]!;
        const gapStart = before.index! + before[0].length;
        const gap = clause.slice(gapStart, mention.index);
        if (!/^\s*and\s+(?:(?:the|my|our)\s+)?$/u.test(gap)) {
          const conjunction = [...gap.matchAll(/\band\b/gu)].at(-1);
          const end = conjunction ? gapStart + conjunction.index! : mention.index!;
          add(end);
          start = end + (conjunction?.[0].length ?? 0);
        }
      }
      const name = forms.get(forms.has(mention[0]) ? mention[0] : mention[0].slice(0, -1));
      if (name) group.push(name);
    }
    add(clause.length);
  }
  return phrases;
}

/** A written minute value needs the same minutes for the same thing in the person's line. */
export function readMinutes(words: string, line: string, name: string, names: readonly string[]): number | undefined {
  const written = /^(\d+(?:[.,]\d+)?|[.,]\d+)\s*(?:minutes?|mins?)$/iu.exec(words.trim());
  if (!written) return;
  const minutes = Number(written[1]!.replace(',', '.'));
  const parts = hoursPhrases(line, [...names, name]).get(hoursName(name)) ?? [];
  if (parts.some(part => !vaguePeriod.test(part) &&
    [...part.matchAll(duration)].some(([, amount, unit, daily]) =>
      unit!.startsWith('m') && Number(amount!.replace(',', '.')) === minutes &&
      (daily || !frequency.test(part))))) return minutes / 60;
}

/** Ask when the person's words do not support the device's reading. */
export function deviceHoursGuesses(line: string, names: readonly string[], items: readonly HoursItem[]): HoursItem[] {
  const phrases = hoursPhrases(line, [...names, ...items.map(item => item.thing_name)]);
  return items.filter(item => {
    const parts = phrases.get(hoursName(item.thing_name)) ?? [];
    const precise = parts.filter(part => !vaguePeriod.test(part));
    if (!precise.length) return true;
    if (item.hours_per_day === 0) return !precise.some(part => unused.test(part) && !notUnused.test(part));
    if (precise.length === parts.length && !precise.some(part => frequency.test(part))) return false;
    return !precise.some(part => [...part.matchAll(duration)].some(([, amount, unit, daily]) =>
      (daily || !frequency.test(part)) &&
      Number(amount!.replace(',', '.')) / (unit!.startsWith('m') ? 60 : 1) === item.hours_per_day));
  });
}

/** The listed things the line names that got no hours, so the screen can ask for them. */
export function unreadThings(line: string, names: readonly string[], items: readonly HoursItem[], conflicts?: ReadonlySet<string>): string[] {
  const listed = new Set(names.map(name => name.toLowerCase()));
  const read = items.map(item => item.thing_name.toLowerCase());
  const unread = new Set<string>();
  let rest = line;
  // Longest first, so "Bedroom TV" is not also taken for "TV".
  for (const name of [...new Set(names)].filter(name => name.trim()).sort((a, b) => b.length - a.length)) {
    if (!rest.match(called(name))) continue;
    rest = rest.replace(called(name), ' ');
    // Read under its own name, or under a longer typed name that is none of the things ("ceiling fan").
    if (conflicts?.has(name.toLowerCase()) ||
      !read.some(typed => typed === name.toLowerCase() || !listed.has(typed) && typed.match(called(name)))) unread.add(name);
  }
  return [...new Set(names)].filter(name => unread.has(name));
}

export function cloudHoursBody(input: { line: string; thing_names: readonly string[] }) {
  return { line: input.line, thing_names: [...input.thing_names] };
}
