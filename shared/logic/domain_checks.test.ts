import { describe, expect, it } from 'vitest';
import labels from '../fixtures/ai/f2_labels.json';
import lines from '../fixtures/ai/f3_lines.json';
import bills from '../fixtures/ai/f4_bills.json';
import meters from '../fixtures/ai/f5_meter.json';
import rates from '../fixtures/ai/f6_rates.json';
import cuts from '../fixtures/ai/f7_cuts.json';
import notes from '../fixtures/ai/f8_note.json';
import allDay from '../fixtures/logic/hours_all_day.json';
import deviceReads from '../fixtures/logic/device_reads.json';
import savingsFixture from '../fixtures/logic/savings.json';
import strings from '../tables/strings.domain.en.json';
import { billSyncRecord, checkBill, type BillAnswer } from './billCheck';
import { allDayHours, cloudHoursBody, deviceHoursGuesses, matchHours, nightGuesses, unreadThings } from './hoursMatch';
import { checkLabel, checkLabelText, cloudLabelPhotoBody, cloudLabelTextBody } from './labelCheck';
import { checkMeter, cloudMeterBody } from './meterCheck';
import { checkRateCards, cloudRateBody } from './rateCheck';
import { builtinCut, builtinNote, cloudCutsBody, cloudNoteBody, fillCut, fillNote } from './slots';
import { allInRate, checkEstimatedBill, formatWholeCost, meterUse, periodDays, savings, splitBill } from './watts';

describe('invented samples', () => {
  it.each(labels.cases)('label: $name', ({ text, answer, expect: want }) => {
    expect(checkLabel(text, answer)).toEqual(want);
  });

  it.each(lines.cases)('hours: $name', ({ names, answer, expect: want, expect_case_insensitive }) => {
    expect(matchHours(answer.items, names)).toEqual(expect_case_insensitive ?? want);
  });

  it.each(allDay.cases)('hours all day: $name', ({ line, names, items, expect: want }) => {
    expect(allDayHours(line, names, items)).toEqual(want);
  });

  it.each(allDay.unread)('hours missing: $name', ({ line, names, items, unread }) => {
    expect(unreadThings(line, names, items)).toEqual(unread);
  });

  it.each(allDay.night)('hours all night: $name', ({ line, names, items, kept, guessed }) => {
    const said = allDayHours(line, names, items);
    const refused = nightGuesses(line, names, said);
    expect(refused.map(item => item.thing_name)).toEqual(guessed);
    expect(said.filter(item => !refused.includes(item))).toEqual(kept);
  });

  it.each(bills.cases)('bill: $name', ({ text, answer, expect: want }) => {
    expect(checkBill(text, answer as BillAnswer)).toEqual(want);
  });

  it.each(deviceReads.hours)('device hours: $name', ({ line, items, guessed }) => {
    expect(deviceHoursGuesses(line, items.map(item => item.thing_name), items).map(item => item.thing_name)).toEqual(guessed);
  });

  it.each(deviceReads.bills)('device bill: $name', ({ start, end, fixed, refused }) => {
    const text = [start.quote, end.quote, fixed?.quote].filter(Boolean).join('\n');
    const answer = { period_start: start, period_end: end, kwh_billed: null, total_amount: null,
      fixed_charges: fixed ?? null, reading_kind: null, prev_reading: null, curr_reading: null };
    expect(checkBill(text, answer).refused).toEqual([]);
    expect(checkBill(text, answer, true).refused).toEqual(refused);
  });

  it.each(meters.cases)('meter: $name', ({ answer, at, last, expect: want }) => {
    expect(checkMeter(answer, at, last)).toEqual(want);
  });

  it.each(rates.cases)('rates: $name', ({ schedule, answer, expect: want }) => {
    expect(checkRateCards(schedule, answer.cards)).toEqual(want);
  });

  it.each(cuts.cases)('cut: $name', ({ answer, names, saving, expect: want }) => {
    expect(answer.cuts.map(cut => fillCut(cut, names, saving, 'USD'))).toEqual([want]);
  });

  it.each([
    ['save {{SAVE_KWH}} and {{SAVE_MONEY}}', 'save 1.49 kWh and '],
    ['save {{SAVE_KWH}} kWh and {{SAVE_MONEY}}', 'save 1.49 kWh and '],
    ['save {{SAVE_KWH}}kWh and {{SAVE_MONEY}}', 'save 1.49kWh and '],
    ['save {{SAVE_KWH}} kilowatt hours and {{SAVE_MONEY}}', 'save 1.49 kilowatt hours and '],
  ])('a cut line names the energy unit: %s', (template, said) => {
    const saving = { kwh: 1.49, cost: { amount: 0.55, currency: 'USD' }, hours: 7, hours_now: 8 } as never;
    const out = fillCut({ thing_name: 'Fridge', text: `At {{HOURS}} hours not {{HOURS_NOW}}, ${template}.` }, ['Fridge'], saving, 'USD');
    expect(out.ok && out.text).toContain(said);
    expect(out.ok && out.text.match(/kwh|kilowatt/gi)).toHaveLength(1);
  });

  it.each(notes.cases)('note: $name', ({ answer, values, expect: want }) => {
    expect(fillNote(answer, values)).toEqual(want);
  });

  it.each(savingsFixture.cases)('saving: $name', ({ change, expect: want }) => {
    const { thing, bill } = savingsFixture;
    const action = change.kind === 'one_hour_less'
      ? { kind: 'one_hour_less' as const } : { kind: 'lower_watts' as const, watts: change.watts! };
    const result = savings(thing, action, periodDays(bill.period_start, bill.period_end)!, allInRate(bill));
    const shown = result && {
      kwh: result.kwh, hours: result.hours, hours_now: result.hours_now, shown: formatWholeCost(result.cost!, 'USD'),
    };
    expect(shown).toEqual(want);
  });
});

describe('fallbacks and boundaries', () => {
  it('needs readable label text and a confirmation', () => {
    expect(checkLabelText({ text: '160 W' }, true)).toBe('160 W');
    expect(checkLabelText({ text: '160 W' }, false)).toBeNull();
    expect(checkLabelText({ text: '  ' }, true)).toBeNull();
  });

  it('counts dates over leap day and rejects a nonexistent date', () => {
    expect(periodDays('2028-02-28', '2028-03-01')).toBe(2);
    expect(periodDays('2026-02-29', '2026-03-01')).toBeNull();
  });

  it('keeps exact totals stable even with decimal arithmetic', () => {
    const { thing, bill } = savingsFixture;
    const bulb = { ...thing, watts: 100, hours_per_day: 1, duty_percent: 100 };
    expect(splitBill([bulb, bulb, bulb], { ...bill, kwh_billed: 9 })).toMatchObject({
      state: 'exact', unexplained_kwh: null, message_key: null,
    });
    expect(allInRate({ ...bill, kwh_billed: 0 })).toBeNull();
  });

  it('flags use over 200 kWh per day and accepts exactly 200', () => {
    const last = { at: '2026-10-01', value: 1000 };
    expect(meterUse({ at: '2026-10-03', value: 1401 }, last)).toEqual({
      ok: true, kwh: 401, per_day: 200.5, flag: 'check the reading',
    });
    expect(meterUse({ at: '2026-10-03', value: 1400 }, last)).toEqual({
      ok: true, kwh: 400, per_day: 200, flag: null,
    });
    expect(checkMeter({ digits: '1 400' }, '2026-10-03', last)).toEqual({ ok: false, reason: 'digits' });
  });

  it('needs more than a 2 percent difference on the bill date', () => {
    const bill = { period_end: '2026-10-31', reading_kind: 'read' as const, curr_reading: 1000 };
    expect(checkEstimatedBill(bill, { at: '2026-10-31', value: 980 }).estimated).toBe(false);
    expect(checkEstimatedBill(bill, { at: '2026-10-30', value: 970 }).estimated).toBe(false);
    expect(checkEstimatedBill(bill, { at: '2026-10-31', value: 979 }).differs).toBe(true);
    expect(checkEstimatedBill({ ...bill, curr_reading: 1 }, { at: '2026-10-31', value: 1.02 }).estimated).toBe(false);
  });

  it('refuses digits in note subjects and bodies', () => {
    expect(fillNote({ subject: 'Check bill 5', body: 'Hello' }, {})).toEqual({ ok: false, reason: 'digits' });
    expect(fillNote({ subject: 'Check bill', body: 'Check reading \u0665' }, {})).toEqual({ ok: false, reason: 'digits' });
  });

  it('blocks unknown and omitted slots and lets the built in text fill', () => {
    const { saving } = cuts.cases[0];
    const cut = builtinCut('Fan');
    expect(fillCut(cut, ['Fan'], saving, 'USD').ok).toBe(true);
    expect(fillCut(cut, ['Lamp'], saving, 'USD')).toEqual({ ok: false, reason: 'thing' });
    expect(fillCut({ ...cut, text: cut.text + ' {{EXTRA}}' }, ['Fan'], saving, 'USD')).toEqual({ ok: false, reason: 'slots' });
    expect(fillCut({ ...cut, text: cut.text.replace('{{HOURS}}', 'each day') }, ['Fan'], saving, 'USD'))
      .toEqual({ ok: false, reason: 'slots' });
    expect(fillNote(builtinNote('estimated'), notes.cases[0].values).ok).toBe(true);
    expect(fillNote(builtinNote('readings_differ'), notes.cases[0].values).ok).toBe(true);
  });

  it('shows the worked example with one estimate notice beside the bar', () => {
    const share = strings.thing_bill_share.replace('{thing}', 'A/C').replace('{share}', '$61 of your $150');
    expect(share).toBe('The A/C is $61 of your $150.');
    expect(`${share} ${strings.estimate_notice}`.match(/estimate/g)).toHaveLength(1);
  });
});

const privateBill = {
  account_number: 'DUMMY ACCOUNT', customer_name: 'SAMPLE CUSTOMER', service_address: 'SAMPLE ADDRESS',
  bill_picture: 'SAMPLE BILL PICTURE', bill_text: 'SAMPLE BILL TEXT', photo_local_id: 'SAMPLE DEVICE ID',
};

function expectNoPrivateFields(body: unknown) {
  const sent = JSON.stringify(body);
  for (const [key, value] of Object.entries(privateBill)) {
    expect(sent).not.toContain(key);
    expect(sent).not.toContain(value);
  }
}

describe('cloud and sync privacy', () => {
  it('requires fresh permission to build either photo body', () => {
    expect(cloudLabelPhotoBody({ image: 'SAMPLE LABEL IMAGE' }, false)).toBeNull();
    expect(cloudMeterBody({ image: 'SAMPLE METER IMAGE' }, false)).toBeNull();
  });

  it.each([
    ['label photo', cloudLabelPhotoBody({ ...privateBill, image: 'SAMPLE LABEL IMAGE' }, true), { image: 'SAMPLE LABEL IMAGE' }],
    ['label text', cloudLabelTextBody({ ...privateBill, text: '120 W' }), { text: '120 W' }],
    ['hours', cloudHoursBody({ ...privateBill, line: 'Fan 4 hours', thing_names: ['Fan'] }), { line: 'Fan 4 hours', thing_names: ['Fan'] }],
    ['meter photo', cloudMeterBody({ ...privateBill, image: 'SAMPLE METER IMAGE' }, true), { image: 'SAMPLE METER IMAGE' }],
    ['rate schedule', cloudRateBody({ ...privateBill, schedule: 'Fixed charge $9.' }), { schedule: 'Fixed charge $9.' }],
    ['cut wording', cloudCutsBody({ ...privateBill, thing_names: ['Fan'] }), { thing_names: ['Fan'] }],
    ['note wording', cloudNoteBody({ ...privateBill, kind: 'estimated' }), { kind: 'estimated' }],
  ])('builds only the allowed fields for %s', (_name, body, allowed) => {
    expect(body).toEqual(allowed);
    expectNoPrivateFields(body);
  });

  it('keeps personal lines and fields out of the bill sync record', () => {
    const { text, answer } = bills.cases[0];
    const mixed = `${text}\n${Object.values(privateBill).join('\n')}`;
    const checked = checkBill(mixed, {
      ...answer as BillAnswer,
      total_amount: { value: 150, quote: mixed },
    });
    expect(checked.ok).toBe(true);
    if (!checked.ok) return;
    const record = billSyncRecord('sample-bill', { ...checked.bill, ...privateBill }, null);
    expectNoPrivateFields(record);
    expect(record).toMatchObject({ total_amount: 15000, kwh_billed: 400 });
    expect(record.quotes).not.toHaveProperty('total_amount');
    expect(record.quotes.kwh_billed).toBe('Use 400 kWh');
  });
});
