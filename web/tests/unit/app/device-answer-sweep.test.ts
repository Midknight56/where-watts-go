import { afterEach, beforeEach, expect, it } from 'vitest';
import { answerJson } from '@kit';
import fixture from '@shared/fixtures/device-answer-sweep.json';
import { labelReadMessage, readLabel } from '../../../src/logic/label';
import { readBill, readHours } from '../../../src/logic/requests';
import { billRead } from '../../../src/logic/bill';
import { t } from '../../../src/app/strings';
import { readHoursValue, readLabelValue } from '../../../src/ai/deviceAnswerReaders';
import { HoursMissing } from '../../../src/screens/S06Hours';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
beforeEach(async () => { core = await boot('&device=available'); });
afterEach(() => stop(core));

const device = { mode: 'ONLY_ON_DEVICE' } as const;
const photo = { base64: 'AA==', mimeType: 'image/png', bytes: 1 };
const fields = (values: Record<string, unknown>) => Object.entries(values);

for (const row of fixture.cases) {
  it(`${row.id} keeps the checked values and reports omissions`, async () => {
    const router = core.app.hybrid.router;
    core.app.demo!.scripts.push({ match: '', steps: [{ text: row.raw }, { text: row.raw }] });
    if (row.read === 'label') {
      const result = await readLabel(router, row.args.text!, device);
      expect(result.side).toBe('device');
      for (const [key, value] of fields(row.expected.values)) expect(Reflect.get(result.facts, key)?.value).toBe(value);
      for (const key of row.expected.blank ?? []) expect(Reflect.get(result.facts, key)).toBeNull();
      expect(result.refused).toEqual(row.expected.blank);
      expect(labelReadMessage(result, Object.values(result.facts).some(Boolean))).toBe(t('label_value_refused'));
    } else if (row.read === 'hours') {
      const result = await readHours(router, row.args.line!, row.args.names!, device);
      expect(result.side).toBe('device');
      expect(Object.fromEntries(result.matched.map(item => [item.thing_name, item.hours_per_day])))
        .toEqual(row.expected.values);
      for (const name of row.expected.blank ?? []) {
        expect(result.unread).toContain(name);
        const [title, message] = HoursMissing({ name, readUnavailable: false }).props.children;
        expect(title.props.children).toBe(name);
        expect(message.props.children).toBe(t('hours_missing'));
      }
    } else {
      const result = await readBill(router, row.args.text ?? '', row.read === 'billphoto' ? photo : undefined);
      expect(result?.side).toBe('device');
      const got = result?.ok ? result.bill : result?.partial;
      for (const [key, value] of fields(row.expected.values)) expect(Reflect.get(got!, key)).toBe(value);
      for (const key of row.expected.blank ?? []) {
        if (key === 'reading_kind') expect(got?.quotes.reading_kind).toBeUndefined();
        else expect(Reflect.get(got!, key)).toBeNull();
      }
      const shown = billRead(result);
      expect(shown.message).toBe(row.expected.blank?.length ? t('required_fields') : null);
      for (const key of row.expected.blank ?? []) {
        expect(Reflect.get(shown.values!, key)).toBe(key === 'reading_kind' ? 'unknown' : '');
      }
    }
  });
}

it('leaves a clock window blank, ignores extra keys, and names dropped entries', async () => {
  const raw = JSON.stringify({ items: [
    { thing_name: 'A/C', hours_per_day: '10PM-6AM' },
    { thing_name: 'Fan', hours_per_day: '3 hrs', extra: 'ignore' },
    { thing_name: 'Heater', hours_per_day: '2-4 h' },
    { hours_per_day: '3 hrs' },
  ], extra: 'ignore' });
  core.app.demo!.scripts.push({ match: '', steps: [{ text: raw }] });
  const result = await readHours(core.app.hybrid.router, 'A/C 10PM-6AM, Fan 3 hrs', ['A/C', 'Fan'], device);
  expect(result.matched).toEqual([{ thing_name: 'Fan', hours_per_day: 3 }]);
  expect(result.unread).toEqual(['A/C', 'Heater', '#4']);
  for (const window of ['10PM-6AM', '9:00-5:00', '0700 to 7 AM']) {
    expect(readHoursValue('/items/0/hours_per_day', window)).toBeUndefined();
  }
});

it('leaves cloud hours answers on the existing path', async () => {
  await openGate(core);
  const items = [{ thing_name: 'Kettle', hours_per_day: 3 }, { thing_name: 'A/C', hours_per_day: 0 }];
  core.app.demo!.scripts.push({ match: '', steps: [{ text: JSON.stringify({ items }), source: 'cloud' }] });
  const result = await readHours(core.app.hybrid.router, 'Kettle 3 times a day, A/C only at night', ['Kettle', 'A/C'],
    { mode: 'ONLY_IN_CLOUD', consentGiven: true });
  expect(result).toMatchObject({ side: 'cloud', matched: items, unread: [], refused: [] });
});

it('keeps a bill unit only when the written unit matches', async () => {
  const fact = (value: string, quote: string) => ({ value, quote });
  for (const [unit, expected] of [['W', ''], ['kWh', '1.5']]) {
    const energy = `1.5 ${unit}`;
    const text = `Oct 1 - Oct 31, 2026. Energy ${energy}. Total $68.40.`;
    const raw = JSON.stringify({
      period_start: fact('Oct 1, 2026', 'Oct 1'),
      period_end: fact('10/31/2026', 'Oct 31'),
      kwh_billed: fact(energy, energy),
      total_amount: fact('$68.40', '$68.40'),
      fixed_charges: null, reading_kind: null, prev_reading: null, curr_reading: null,
    });
    core.app.demo!.scripts.push({ match: text, steps: [{ text: raw }] });
    expect(billRead(await readBill(core.app.hybrid.router, text))).toMatchObject({
      values: { period_start: '2026-10-01', period_end: '2026-10-31', kwh_billed: expected, total_amount: '68.4' },
      message: expected ? null : t('required_fields'),
    });
  }
  expect(readLabelValue('/volts/value', '230V')).toBe(230);
  expect(readLabelValue('/volts/value', '230 W')).toBeUndefined();
});

it('uses a second writing of a slash date only when it establishes one order', async () => {
  const selected = { value: '10/01/2026', quote: 'From 10/01/2026' };
  const raw = JSON.stringify({
    period_start: selected, period_end: null, kwh_billed: null, total_amount: null,
    fixed_charges: null, reading_kind: null, prev_reading: null, curr_reading: null,
  });
  const dates = ['From 10/01/2026', 'From 10/01/2026 (October 1, 2026)',
    'From 10/01/2026 (October 1, 2026 or January 10, 2026)'];
  for (const [index, source] of dates.entries()) {
    core.app.demo!.scripts.push({ match: source, steps: [{ text: raw }] });
    const result = await readBill(core.app.hybrid.router, source);
    expect(result?.ok === false && result.partial.period_start).toBe(index === 1 ? '2026-10-01' : null);
  }
});

for (const [feature, id] of [
  ['f2_label', 'wwg-label-08'], ['f3_hours', 'wwg-hours-06'],
  ['f4_bill', 'wwg-bill-02'], ['f4_bill', 'wwg-billphoto-01'],
] as const) {
  it(`${id} stays refused on the cloud path`, async () => {
    await openGate(core);
    const raw = fixture.cases.find(row => row.id === id)!.raw;
    core.app.demo!.scripts.push({ match: '', steps: [{ text: raw }, { text: raw }] });
    const options = { opts: { mode: 'ONLY_IN_CLOUD', consentGiven: true } } as const;
    const result = await core.app.hybrid.router.runChecked(feature, { prompt: 'Recorded read' }, options);
    expect(result.ok).toBe(false);
    if (feature === 'f4_bill') {
      expect(core.app.demo!.calls).toHaveLength(0);
      expect(core.app.hybrid.guard.check('ai/f4_bill.schema.json', answerJson(raw)).ok).toBe(false);
    } else expect(core.app.demo!.calls.map(call => call.source)).toEqual(['cloud', 'cloud']);
  });
}
