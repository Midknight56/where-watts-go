// A phone model answers in Markdown ("1. **Circle**"). Every place that shows model words shows plain text: the marks
// go and the words stay. The person's own words, and quotes checked against them, are never changed.
import { describe, expect, it, vi } from 'vitest';
import type { Router } from '@kit';
import examples from '@shared/prompts/device_examples.json';
import { readBill, readHours, readLabelPhoto, writeCuts, writeProviderNote } from '../../src/logic/requests';

/** A router that gives [value] as the model's answer, through the caller's own check. */
const answering = (value: unknown, source = 'device') => ({
  willUseCloud: async () => false,
  describe: () => ({}),
  runChecked: async (_id: string, _input: unknown, o?: { check?: (v: never) => { ok: boolean } }) =>
    o?.check && !o.check(value as never).ok ? { ok: false, reason: 'app_check' } : { ok: true, value, source },
}) as unknown as Router;
const picture = { mimeType: 'image/jpeg', base64: '', bytes: 1 };

const recordedCuts = [
  "Cut {{SAVE_MONEY}} for A/C, save {{SAVE_KWH}} KWH, estimate {{HOURS}} hours, now {{HOURS_NOW}} hours.",
  "A/C - {{SAVE_MONEY}} - {{SAVE_KWH}} - {{HOURS}} hours - {{HOURS_NOW}} hours",
  "Cut {{SAVE_MONEY}} for A/C, {{SAVE_KWH}} kWh, {{HOURS}} hours, {{HOURS_NOW}} hours.",
  "Cut {{SAVE_MONEY}} for energy savings, using {{SAVE_KWH}} KWH and {{HOURS}} hours, now at {{HOURS_NOW}}",
  "Cut the A/C to {{SAVE_MONEY}} and {{SAVE_KWH}}, saving {{HOURS}} of energy, now {{HOURS_NOW}}",
  "Cut {{SAVE_MONEY}} for {{SAVE_KWH}} and {{HOURS}} hours, adjusting from {{HOURS_NOW}}",
  "Cut A/C to save {{SAVE_MONEY}} and {{SAVE_KWH}} over {{HOURS}} hours, compared to {{HOURS_NOW}}.",
  "Cut {{HOURS}} hours to {{SAVE_KWH}}, saving {{SAVE_MONEY}}.",
  "Light bulb changes save {{SAVE_MONEY}} & {{SAVE_KWH}}, implementing {{HOURS}} hours of brightness changes, now {{HOURS_NOW}}",
];
const recordedNotes = [
  "Dear [Power Provider Name],\n\nI am writing to politely request a review of my recent bill, dated {{BILL_DATE}}.  The bill appears to be based on an estimated reading.\n\nPlease check the account {{ACCOUNT}} and verify the accuracy of the billing.\n\nThank you for your time and assistance.\n\nSincerely,\n{{NAME}}\n\n readings: {{READINGS_TABLE}}",
  "Dear {{POWER_PROVIDER}},",
  "the readings taken on {{READINGS_TABLE}} are attached",
  "Could you please check the estimated reading for Example Power?",
  "Could you please check the estimated reading with Bill?",
  "Could you please check the estimated reading on bill two?",
  "Could you please check the estimated reading? Could you please check the bill?",
  "Could you please check the bill?",
];

describe('checked wording', () => {
  it.each(recordedCuts)('refuses a recorded cut reply: %s', async text => {
    const side = vi.fn();
    expect(await writeCuts(answering({ cuts: [{ thing_name: 'A/C', text }] }), ['A/C', 'Fridge'], {}, side)).toEqual([]);
    expect(side).not.toHaveBeenCalled();
  });
  it.each([
    { thing_name: 'A/C', text: 'Start with the A/C and turn off the Fridge.' },
    { thing_name: 'Fridge', text: 'Start with the Fridge.' },
    { thing_name: 'A/C', text: 'Start with the Fridge.' },
    { thing_name: 'A/C', text: 'Start with the A/C first. Start with the A/C.' },
    { thing_name: 'A/C', text: 'Start with the [A/C].' },
    { thing_name: 'A/C', text: 'Start with the A/C one hour.' },
  ])('refuses a cut sentence: $text', async cut => {
    expect(await writeCuts(answering({ cuts: [cut] }), ['A/C', 'Fridge'], {})).toEqual([]);
  });
  it('requires a single cut entry', async () => {
    const cut = { thing_name: 'A/C', text: 'Start with the A/C.' };
    expect(await writeCuts(answering({ cuts: [cut, cut] }), ['A/C'], {})).toEqual([]);
  });
  it('accepts a single recommendation for the first thing', async () => {
    const cut = { thing_name: 'A/C', text: 'Start with the A/C.' };
    expect(await writeCuts(answering({ cuts: [cut] }), ['A/C', 'Fridge'], {})).toEqual([cut]);
  });
  it.each(recordedNotes)('refuses a provider reply: %s', async body => {
    const side = vi.fn();
    expect(await writeProviderNote(answering({ subject: 'Please check', body }), 'estimated', {}, side)).toBeNull();
    expect(side).not.toHaveBeenCalled();
  });
  it('accepts both phone examples through the same checks used on cloud replies', async () => {
    const side = vi.fn();
    const cut = examples.f7_cuts.answer;
    expect(await writeCuts(answering(cut, 'cloud'), ['Jade kiln', 'Fan'], {}, side)).toEqual(cut.cuts);
    expect(await writeProviderNote(answering(examples.f8_note.answer, 'cloud'), 'readings_differ', {}, side))
      .toBe(examples.f8_note.answer.body);
    expect(side.mock.calls).toEqual([['cloud'], ['cloud']]);
    expect(await writeProviderNote(answering(examples.f8_note.answer, 'cloud'), 'estimated')).toBeNull();
  });
  it('ignores the model subject even when it has digits', async () => {
    const body = 'Could you please check the estimated reading on my bill?';
    expect(await writeProviderNote(answering({ subject: 'Refund 123', body }), 'estimated')).toBe(body);
  });
});


describe('model words are shown as plain text', () => {
  it('label photo words', async () => {
    expect(await readLabelPhoto(answering({ text: '**Model X** 150 W' }), picture, false)).toBe('Model X 150 W');
  });
  it('hours: a marked name still matches its thing', async () => {
    const out = await readHours(answering({ items: [{ thing_name: '**Fridge**', hours_per_day: 10 }] }), 'fridge 10 hours', ['Fridge'], {});
    expect(out.matched.map((m) => m.thing_name)).toEqual(['Fridge']);
    expect(out.pick).toEqual([]);
  });
  it('a photo bill shows its quotes without marks', async () => {
    const fact = (value: unknown, words: string) => ({ value, quote: `**${words}**` });
    const answer = { period_start: fact('2026-10-01', 'From 2026-10-01'), period_end: fact('2026-10-31', 'To 2026-10-31'),
      kwh_billed: fact(400, 'Energy used 400 kWh'), total_amount: fact(150, 'Total 150.00'), fixed_charges: null, reading_kind: null, prev_reading: null, curr_reading: null };
    const out = await readBill(answering(answer), '', picture);
    expect(out && out.ok && out.bill.quotes.kwh_billed).toBe('Energy used 400 kWh');
  });
  it('refuses marked cut wording', async () => {
    const text = 'Start with the Fridge.';
    const out = await writeCuts(answering({ cuts: [{ thing_name: '**Fridge**', text: `**${text}**` }] }), ['Fridge'], {});
    expect(out).toEqual([]);
  });
  it('refuses marked provider wording', async () => {
    const out = await writeProviderNote(answering({ subject: 'Bill check', body: 'Could you please **check** the estimated reading?' }), 'estimated');
    expect(out).toBeNull();
  });
});
