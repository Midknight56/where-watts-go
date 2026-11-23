import { expect, it } from 'vitest';
import { billView } from '../../src/logic/watts';
import records from '@shared/fixtures/logic/domain_records.json';
import type { BillUse, ThingUse } from '@shared/logic/watts';

const bill = records.cases[2]!.record as BillUse;
const label = records.cases[1]!.record as ThingUse & { name: string };
const things = [
  label,
  { ...label, name: 'Fridge', watts: 100, hours_per_day: 24, duty_percent: 100 },
  { ...label, name: 'Fan', watts: 100, hours_per_day: 8, duty_percent: 100 },
  { ...label, name: 'TV', watts: 200, hours_per_day: 4, duty_percent: 100 },
  { ...label, name: 'Light', watts: 100, hours_per_day: 12, duty_percent: 100 },
];

it('shows five things, the unexplained slice and the worked bill amount', () => {
  const view = billView(things, bill, 'USD');
  expect(view.split.slices).toHaveLength(5);
  expect(view.split.unexplained_kwh).toBeCloseTo(82);
  expect(view.headline).toBe('The A/C is $61 of your $150.');
  expect(view.line).toBe('Your list explains 318 of 400 kWh.');
});

it('shows daily kWh only without a bill', () => {
  const view = billView(things, null, 'USD');
  expect(view.split.slices.every(slice => slice.cost === null)).toBe(true);
  expect(view.rows[0]).toContain('kWh a day');
  expect(view.headline).toBeNull();
});

it('shows the overshoot without drawing an unexplained slice', () => {
  const view = billView(things, { ...bill, kwh_billed: 100 }, 'USD');
  expect(view.line).toBe('Your list adds up to 318 kWh. The bill shows 100 kWh.');
  expect(view.split.unexplained_kwh).toBeNull();
  expect(view.split.slices.every(slice => slice.kwh >= 0)).toBe(true);
});
