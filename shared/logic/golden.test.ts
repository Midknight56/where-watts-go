import { describe, expect, it } from 'vitest';
import { checkLabel } from './labelCheck';
import { checkCutText } from './slots';
import {
  allInRate,
  checkEstimatedBill,
  energyPerDay,
  formatBillShare,
  meterUse,
  periodDays,
  splitBill,
} from './watts';

const ac = {
  name: 'A/C', watts: 1350, volts: null, amps: null, kwh_per_year: null,
  hours_per_day: 8, duty_percent: 50,
};
const bill = {
  period_start: '2026-10-01', period_end: '2026-10-31', kwh_billed: 400, total_amount: 15000,
};

describe('power bill goldens', () => {
  it('explains the worked example from label to dollars', () => {
    expect(energyPerDay(ac)).toEqual({ source: 'watts', watts: 1350, kwh: 5.4 });
    expect(periodDays(bill.period_start, bill.period_end)).toBe(30);
    const rate = allInRate(bill)!;
    expect(rate).toEqual({ total_cents: 15000, kwh: 400 });
    expect(rate.total_cents / 100 / rate.kwh).toBe(0.375);
    const split = splitBill([ac], bill);
    expect(split.slices[0]).toMatchObject({ name: 'A/C', kwh: 162, cost: { total_cents: 15000, kwh: 400, share_kwh: 162 } });
    const cost = split.slices[0].cost!;
    expect(cost.share_kwh * cost.total_cents / cost.kwh).toBe(6075);
    expect(formatBillShare(split.slices[0].cost!, 'USD')).toBe('$61 of your $150');
  });

  it('uses written watts before volts times amps', () => {
    expect(energyPerDay({ ...ac, volts: 120, amps: 10 }).source).toBe('watts');
    expect(energyPerDay({ ...ac, watts: null, volts: 120, amps: 10 })).toEqual({
      source: 'label_maximum', watts: 1200, kwh: 4.8,
    });
  });

  it('uses written yearly energy as a daily average', () => {
    expect(energyPerDay({ ...ac, watts: null, kwh_per_year: 365 })).toEqual({
      source: 'kwh_per_year', watts: null, kwh: 1,
    });
  });

  it('keeps the unexplained slice below the bill', () => {
    expect(splitBill([ac], bill)).toMatchObject({
      state: 'under', explained_kwh: 162, billed_kwh: 400, unexplained_kwh: 238,
    });
  });

  it('reports an overshoot without a negative slice', () => {
    expect(splitBill([ac, ac, ac], bill)).toMatchObject({
      state: 'over', explained_kwh: 486, billed_kwh: 400, unexplained_kwh: null,
      message_key: 'split_over',
    });
  });

  it('uses daily energy slices without a bill', () => {
    expect(splitBill([ac], null)).toMatchObject({
      state: 'no_bill', explained_kwh: 5.4, billed_kwh: null, unexplained_kwh: null,
      slices: [{ name: 'A/C', kwh: 5.4, cost: null }],
    });
  });

  it('refuses a meter reading lower than the last', () => {
    expect(meterUse({ at: '2026-10-02', value: 99 }, { at: '2026-10-01', value: 100 })).toEqual({
      ok: false, reason: 'lower',
    });
  });

  it('reports a bill that says it is estimated', () => {
    expect(checkEstimatedBill({ ...bill, reading_kind: 'estimated', curr_reading: null }, null)).toEqual({
      estimated: true, stated: true, differs: false,
    });
  });

  it('reports a reading on the bill date more than two percent away', () => {
    expect(checkEstimatedBill({ ...bill, reading_kind: 'read', curr_reading: 1000 }, {
      at: '2026-10-31', value: 1021,
    })).toEqual({ estimated: true, stated: false, differs: true });
  });

  it('flags watts more than fifteen percent away from volts times amps', () => {
    const text = 'Rated 1000 W, 120 V, 10 A';
    expect(checkLabel(text, {
      watts: { value: 1000, quote: '1000 W' }, volts: { value: 120, quote: '120 V' },
      amps: { value: 10, quote: '10 A' }, kwh_per_year: null,
    }).flag).toBe('check the label');
  });

  it('refuses a digit in cut wording', () => {
    expect(checkCutText({ thing_name: 'A/C', text: 'Save 5 with {{SAVE_MONEY}}.' }, ['A/C'])).toEqual({
      ok: false, reason: 'digits',
    });
  });
});
