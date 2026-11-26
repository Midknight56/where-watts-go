import { expect, it, vi } from 'vitest';
import type { Router } from '@kit';
import { readMeterPhoto } from '../../../src/logic/requests';

const image = { mimeType: 'image/png', base64: 'ZmFrZQ==', bytes: 4 };
const read = (value: { digits: string; unit?: string; meter_number?: string }, source: 'device' | 'cloud' = 'device') =>
  readMeterPhoto({
    runChecked: vi.fn().mockResolvedValue({ ok: true, source, value }),
    willUseCloud: vi.fn().mockResolvedValue(source === 'cloud'),
  } as unknown as Router, image, '2026-10-31', null, { cloud: source === 'cloud' });

it.each([
  ['kWh above 01234.7', '012347'],
  ['TOTAL kWh 88213 and PEAK kWh 01120', '8821301120'],
  ['GAS METER, 03321 m3', '03321'],
  ['MODEL FOCUS AX, SERIAL 12345678', '12345678'],
  ['SN 884213, kWh, 00912, 240V', '8842130091224060200'],
])('keeps the recorded wrong reading off the screen for %s', async (_picture, digits) => {
  expect((await read({ digits }))?.ok).toBe(false);
});

it.each([['01234', 'kWh', 1234], ['45598', 'kWh', 45598], ['07210', 'KILOWATTHOURS', 7210]])(
  'reads %s with its printed unit %s', async (digits, unit, value) => {
    expect(await read({ digits, unit, meter_number: '' })).toMatchObject({ ok: true, reading: { value } });
  });

it.each([
  { digits: '8821301120', unit: 'kWh' },
  { digits: '03321', unit: 'm3' },
  { digits: '12345678', unit: 'kWh' },
  { digits: '', unit: '' },
])('checks the unit and whole-number length in %o', async answer => {
  expect((await read(answer))?.ok).toBe(false);
});

it('still accepts an old cloud answer', async () => {
  expect(await read({ digits: '01234' }, 'cloud')).toMatchObject({ ok: true, reading: { value: 1234 } });
});

it('reads only the whole portion when the phone follows the new prompt', async () => {
  expect(await read({ digits: '01234', unit: 'kWh', meter_number: '' })).toMatchObject({ ok: true, reading: { value: 1234 } });
  expect(await read({ digits: '88213', unit: 'kWh', meter_number: '' })).toMatchObject({ ok: true, reading: { value: 88213 } });
});
