import { describe, expect, it } from 'vitest';
import strings from '../tables/strings.domain.en.json';
import savingsFixture from '../fixtures/logic/savings.json';
import { builtinCut, cloudCutsBody, fillCut } from './slots';
import { allInRate, periodDays, savings, sliceLine, splitBill, splitLine, type BillUse, type ThingUse } from './watts';

const ac: ThingUse & { name: string } = {
  name: 'A/C', watts: 1350, volts: null, amps: null, kwh_per_year: null, hours_per_day: 8, duty_percent: 50,
};
const bill = (kwh_billed: number): BillUse => ({
  period_start: '2026-10-01', period_end: '2026-10-31', kwh_billed, total_amount: 15000,
});

describe('split lines over and under the bill (S08)', () => {
  it('says what the list adds up to when it is over the bill', () => {
    const split = splitBill([ac], bill(100));
    expect(split).toMatchObject({ state: 'over', explained_kwh: 162, billed_kwh: 100 });
    expect(splitLine(split, 'USD')).toBe('Your list adds up to 162 kWh. The bill shows 100 kWh.');
    expect(sliceLine(split, split.slices[0], 'USD')).toBe('162 kWh · about $243');
  });

  it('keeps the under case wording', () => {
    const split = splitBill([ac], bill(400));
    expect(splitLine(split, 'USD')).toBe('Your list explains 162 of 400 kWh.');
    expect(sliceLine(split, split.slices[0], 'USD')).toBe('162 kWh · $61 of your $150');
  });

  it('has no split line and a plain energy row without a bill', () => {
    const split = splitBill([ac], null);
    expect(splitLine(split, 'USD')).toBeNull();
    expect(sliceLine(split, split.slices[0], 'USD')).toBe('5.4 kWh');
  });
});

describe('cut line with the hours now (S09)', () => {
  it('fills HOURS_NOW from the thing, 8 h to 7 h', () => {
    const { thing, bill: demo } = savingsFixture;
    const saving = savings(thing, { kind: 'one_hour_less' }, periodDays(demo.period_start, demo.period_end)!, allInRate(demo))!;
    expect(saving.hours_now).toBe(8);
    expect(fillCut(builtinCut('A/C'), ['A/C'], saving, 'USD')).toEqual({
      ok: true, text: 'Run it 7 hours a day instead of 8 to save about 20.25 kWh and $8 a month.',
    });
  });

  it('sends the names in saving order for the cloud tip', () => {
    expect(cloudCutsBody({ thing_names: ['A/C', 'Fan'] })).toEqual({ thing_names: ['A/C', 'Fan'] });
  });
});

describe('workspace name hint', () => {
  it('is Home', () => {
    expect(strings.workspace_name_hint).toBe('Home');
  });
});
