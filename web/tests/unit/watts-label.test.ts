import { afterEach, expect, it, vi } from 'vitest';
import { boot, stop } from './app/boot';
import { readLabel, labelOptions, labelReadMessage, typicalSummary } from '../../src/logic/label';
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

it.each([
  { raw: { value: null, quote: '' }, refused: [], message: null },
  { raw: null, refused: [], message: null },
  { raw: '', refused: [], message: null },
  { raw: '  ', refused: [], message: null },
  { raw: { value: '  ', quote: null }, refused: [], message: null },
  { raw: { value: '120', quote: 'rated 120' }, refused: ['volts'], message: 'This value is missing from the label.' },
  { raw: { value: null, quote: 'rated 120' }, refused: ['volts'], message: 'This value is missing from the label.' },
  { raw: 120, refused: ['volts'], message: 'This value is missing from the label.' },
])('reads the lamp with an omitted volts value of $raw', async ({ raw, refused, message }) => {
  core = await boot('&device=available');
  const router = core.app.hybrid.router;
  const text = 'Lamp rated 7.5 W';
  vi.spyOn(router, 'runChecked').mockResolvedValueOnce({
    ok: true, tries: 1, source: 'device', sourceReported: true, text: '',
    modelName: null, modelIndex: null, ms: 0, mode: 'ONLY_ON_DEVICE', bytesUp: 0,
    value: { watts: { value: 7.5, quote: text }, volts: null, amps: null, kwh_per_year: null },
    leftOut: [{ path: '/volts', raw }],
  });

  const result = await readLabel(router, text);
  expect(result.facts.watts?.value).toBe(7.5);
  expect(result.facts.volts).toBeNull();
  expect.soft(result.refused).toEqual(refused);
  expect(labelReadMessage(result, true)).toBe(message);
});
