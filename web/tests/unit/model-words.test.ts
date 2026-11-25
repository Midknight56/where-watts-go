// A phone model answers in Markdown ("1. **Circle**"). Every place that shows model words shows plain text: the marks
// go and the words stay. The person's own words, and quotes checked against them, are never changed.
import { describe, expect, it } from 'vitest';
import type { Router } from '@kit';
import { readBill, readHours, readLabelPhoto, writeCuts, writeProviderNote } from '../../src/logic/requests';

/** A router that gives [value] as the model's answer, through the caller's own check. */
const answering = (value: unknown) => ({
  willUseCloud: async () => false,
  describe: () => ({}),
  runChecked: async (_id: string, _input: unknown, o?: { check?: (v: never) => { ok: boolean } }) =>
    o?.check && !o.check(value as never).ok ? { ok: false, reason: 'app_check' } : { ok: true, value, source: 'device' },
}) as unknown as Router;
const picture = { mimeType: 'image/jpeg', base64: '', bytes: 1 };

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
  it('cut list lines', async () => {
    const text = 'Run it {{HOURS}} hours a day instead of {{HOURS_NOW}} to save {{SAVE_KWH}} and {{SAVE_MONEY}}.';
    const out = await writeCuts(answering({ cuts: [{ thing_name: '**Fridge**', text: `**${text}**` }] }), ['Fridge'], {});
    expect(out).toEqual([{ thing_name: 'Fridge', text }]);
  });
  it('provider note', async () => {
    const body = 'Hello,\n\nPlease check the bill dated {{BILL_DATE}} for account {{ACCOUNT}}.\n\n{{READINGS_TABLE}}\n\nThank you,\n{{NAME}}';
    const out = await writeProviderNote(answering({ subject: '## Please check my bill', body: body.replace('Please check', '**Please check**') }), 'estimated');
    expect(out).toEqual({ subject: 'Please check my bill', body });
  });
});
