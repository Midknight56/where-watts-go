import { afterEach, beforeEach, expect, it } from 'vitest';
import fixture from '@shared/fixtures/meter-serial-sweep.json';
import { readMeterPhoto } from '../../../src/logic/requests';
import { boot, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
beforeEach(async () => { core = await boot('&device=available'); });
afterEach(() => stop(core));

function read(raw: string) {
  core.app.demo!.scripts.splice(0, Infinity, { match: '', steps: [{ text: raw }, { text: raw }] });
  return readMeterPhoto(core.app.hybrid.router, { mimeType: 'image/png', base64: 'AA==', bytes: 1 },
    '2026-10-31', null, { cloud: false });
}

it('refuses both recorded readings when the meter number field is missing', async () => {
  expect(await read(fixture.before)).toMatchObject({ ok: false });
  expect(await read(fixture.after)).toMatchObject({ ok: false });
});

it('refuses digits that repeat the separately reported meter number', async () => {
  expect(await read(fixture.withDuplicateSerial)).toEqual({ ok: false, reason: 'digits' });
});

it('uses the reading when the separately reported meter number differs', async () => {
  expect(await read(fixture.withSeparateSerial)).toMatchObject({ ok: true, reading: { value: 912 } });
});
