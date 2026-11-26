import strings from '../tables/strings.domain.en.json';
import { formatWholeCost, type Savings } from './watts';

const cutSlots = ['SAVE_MONEY', 'SAVE_KWH', 'HOURS', 'HOURS_NOW'] as const;
const noteSlots = ['NAME', 'ACCOUNT', 'READINGS_TABLE', 'BILL_DATE'] as const;
const slotPattern = /\{\{([A-Z][A-Z_]*)\}\}/g;
const digits = /\p{Nd}/u;
// The energy slot holds a bare number: a line that gives it no unit gets one.
const bareEnergy = /\{\{SAVE_KWH\}\}(?!\s*(?:kWh|kilowatt))/gi;

export interface CutText { thing_name: string; text: string }
export interface NoteText { subject: string; body: string }
export type NoteCase = 'estimated' | 'readings_differ';
type SlotValues<T extends string> = Partial<Record<T, string>>;
type NoteValues = SlotValues<typeof noteSlots[number]>;

export function checkCutText(cut: CutText, names: readonly string[]) {
  if (digits.test(cut.text)) return { ok: false, reason: 'digits' } as const;
  if (!names.includes(cut.thing_name)) return { ok: false, reason: 'thing' } as const;
  return { ok: true } as const;
}

export function checkNoteText(note: NoteText) {
  if (digits.test(note.subject) || digits.test(note.body)) return { ok: false, reason: 'digits' } as const;
  return { ok: true } as const;
}

function fillSlots(parts: string[], required: readonly string[], values: SlotValues<string>): string[] | null {
  const expected = new Set(required);
  const found = new Set<string>();
  let missing = false;
  const filled = parts.map(part => part.replace(slotPattern, (slot, name: string) => {
    const value = Object.hasOwn(values, name) ? values[name] : undefined;
    if (!expected.has(name) || !value?.trim()) {
      missing = true;
      return slot;
    }
    found.add(name);
    return value;
  }));
  return missing || found.size !== expected.size || filled.some(part => /\{\{|\}\}/.test(part)) ? null : filled;
}

export function fillCut(cut: CutText, names: readonly string[], saving: Savings, currency: string, locale = 'en-US') {
  const check = checkCutText(cut, names);
  if (!check.ok) return check;
  const number = new Intl.NumberFormat(locale, { maximumFractionDigits: 2 });
  const filled = fillSlots([cut.text.replace(bareEnergy, '{{SAVE_KWH}} kWh')], cutSlots, {
    SAVE_MONEY: saving.cost ? formatWholeCost(saving.cost, currency, locale) : undefined,
    SAVE_KWH: number.format(saving.kwh),
    HOURS: number.format(saving.hours),
    HOURS_NOW: number.format(saving.hours_now),
  });
  return filled ? { ok: true, text: filled[0] } as const : { ok: false, reason: 'slots' } as const;
}

// Only a successful result can be used for Copy or Share. Values stay on this device.
export function fillNote(note: NoteText, values: NoteValues) {
  const check = checkNoteText(note);
  if (!check.ok) return check;
  const filled = fillSlots([note.subject, note.body], noteSlots, values);
  return filled ? { ok: true, subject: filled[0], body: filled[1] } as const : { ok: false, reason: 'slots' } as const;
}

export function builtinCut(thing_name: string): CutText {
  return { thing_name, text: strings.cut_builtin };
}

export function builtinNote(kind: NoteCase, request?: string): NoteText {
  const body = request ? strings.note_body_request.replace('{{REQUEST}}', request)
    : kind === 'estimated' ? strings.note_body_estimated : strings.note_body_readings_differ;
  return { subject: strings.note_subject, body };
}

export function cloudCutsBody(input: { thing_names: readonly string[] }) {
  return { thing_names: [...input.thing_names] };
}

export function cloudNoteBody(input: { kind: NoteCase }) {
  return { kind: input.kind };
}
