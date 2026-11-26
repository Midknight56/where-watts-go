// A pasted bill with one field the check refuses used to come back empty, and the person typed everything (a Pixel,
// 26 Nov 2026). The fields that pass are filled now, and only the refused one stays blank for the person.
import { afterEach, describe, expect, it } from 'vitest';
import { boot } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => core?.app.hybrid.queue.stop());

const LINE = 'Nova Power bill. Service from Oct 1 to Oct 31, 2026. Energy used 412 kWh. Amount due $68.40.';
const fact = (value: unknown, quote: string) => ({ value, quote });
const answer = (facts: Record<string, unknown>) => JSON.stringify({ period_start: null, period_end: null, kwh_billed: null,
  total_amount: null, fixed_charges: null, reading_kind: null, prev_reading: null, curr_reading: null, ...facts });

async function read(text: string) {
  core = await boot('&device=available', { seedWorkspace: true });
  core.app.demo!.scripts.push({ match: '', steps: [{ text }] });
  const { readBill } = await import('../../../src/logic/requests');
  const { billRead } = await import('../../../src/logic/bill');
  return billRead(await readBill(core.app.hybrid.router, LINE));
}

describe('a bill read keeps the fields that pass', () => {
  it('one refused date leaves only that field blank', async () => {
    const out = await read(answer({ period_start: fact('2027-10-01', 'Service from Oct 1'), period_end: fact('2026-10-31', 'Oct 31'),
      kwh_billed: fact(412, 'Energy used 412 kWh'), total_amount: fact(68.4, 'Amount due $68.40') }));
    expect(out.message).toBe('Check the required fields.');
    expect(out.side).toBe('device');
    expect(out.values).toMatchObject({ period_start: '', period_end: '2026-10-31', kwh_billed: '412', total_amount: '68.4' });
    expect(out.quotes.period_end).toBe('Oct 31');
  });
  it('a read with nothing that passes says to type the bill', async () => {
    const out = await read(answer({ kwh_billed: fact(500, 'Energy used 500 kWh') }));
    expect([out.message, out.values, out.side]).toEqual(['Use the typed fields to add this bill.', null, null]);
  });
});
