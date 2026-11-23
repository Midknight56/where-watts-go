import { afterEach, expect, it } from 'vitest';
import { boot, openGate, stop } from './app/boot';
import { features } from '../../src/ai/features';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

it('keeps F4 on the device even with cloud help and a saved yes', async () => {
  core = await boot('&device=unavailable');
  await openGate(core);
  const feature = features.find(item => item.schemaId === 'ai/f4_bill.schema.json');
  expect(feature).toMatchObject({ mode: 'ONLY_ON_DEVICE', deviceOnly: true });
  await core.saveConsent({ text_features: [feature!.id] });
  await expect(core.app.hybrid.router.run(feature!.id, { prompt: 'Energy used 400 kWh' }, { consentGiven: true })).rejects.toBeDefined();
  expect(core.app.demo!.calls.filter(call => call.source === 'cloud')).toHaveLength(0);
});

it('accepts a bill typed in without a model', async () => {
  const { typedBill } = await import('../../src/logic/bill');
  expect(typedBill({ period_start: '2026-10-01', period_end: '2026-10-31', kwh_billed: '400', total_amount: '150.00' }))
    .toMatchObject({ ok: true, bill: { kwh_billed: 400, total_amount: 15000, reading_kind: 'unknown' } });
});
