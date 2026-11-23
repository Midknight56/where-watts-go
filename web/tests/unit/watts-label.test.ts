import { afterEach, expect, it } from 'vitest';
import { boot, stop } from './app/boot';
import { readLabel, labelOptions, typicalSummary } from '../../src/logic/label';
import { typicalRows } from '@shared/logic/typical';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('keeps only the values found in the label and shows the mismatch', async () => {
  core = await boot('&device=available');
  const text = 'Rated 900 W, 120 V, 10 A';
  core.app.demo!.scripts.push({ match: text, steps: [{ text: JSON.stringify({
    watts: { value: 900, quote: '900 W' }, volts: { value: 120, quote: '120 V' },
    amps: { value: 10, quote: '10 A' }, kwh_per_year: { value: 240, quote: '240 kWh per year' },
  }) }] });
  const label = await readLabel(core.app.hybrid.router, text);
  expect(label.facts.kwh_per_year).toBeNull();
  expect(label.flag).toBe('Check the label');
});

it('offers typing and typical values with no model, and marks the source', () => {
  expect(labelOptions({ kind: 'no_api' }, false)).toEqual(['type', 'typical']);
  expect(typicalSummary(typicalRows()[0]!.id)?.source).toBe('Typical, not yours');
});
