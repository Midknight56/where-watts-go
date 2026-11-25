// This app's design gives no feature a "Do not ask again": a send needs a yes on the sheet. So no feature may keep a
// standing yes: each send shows the sheet, and queued work does not send on a saved yes.
import { afterEach, expect, it, vi } from 'vitest';
import { answerAsks, boot, openGate, stop } from './boot';
import * as coreModule from '../../../src/app/core';
import { rateQueue } from '../../../src/logic/requests';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => { await stop(core); vi.restoreAllMocks(); });

const features = ['f1_label_text', 'f2_label', 'f3_hours', 'f4_bill', 'f5_meter', 'f6_rates', 'f7_cuts', 'f8_note', 'model_test'];

it('no feature can be remembered, and an old saved yes does not skip the sheet', async () => {
  core = await boot('', { seedWorkspace: true });
  await openGate(core);
  const { preview, router } = core.app.hybrid;
  expect(features.filter((f) => preview.canRemember(f))).toEqual([]);
  await preview.setDontAsk('f6_rates', true);
  expect(preview.dontAsk('f6_rates')).toBe(false);
  const asks = answerAsks(core, 'not_now');
  // "Not now" ends the call: what counts is that the sheet was shown at all.
  await expect(router.run('f6_rates', { prompt: 'Energy rate is 14.2 cents per kWh.' }, { mode: 'ONLY_IN_CLOUD' })).rejects.toThrow();
  asks.stop();
  expect(asks.seen).toEqual(['f6_rates']);
});

it('queued work does not send on a saved yes', async () => {
  core = await boot('', { seedWorkspace: true });
  const app = core.app;
  vi.spyOn(coreModule, 'cloudOpen').mockReturnValue(true);
  app.state.online = true;
  app.state.consent = { ...app.state.consent, text_features: ['f6_rates'] };
  const sent = vi.fn().mockResolvedValue({ ok: true, value: { cards: [] }, source: 'cloud' });
  app.hybrid.router.runChecked = sent as never;
  const rates = rateQueue()!;
  rates.queue.start();
  const schedule = 'Energy rate is 14.2 cents per kWh.';
  const workspace = app.repo.snap().workspace!.id;
  await rates.queue.enqueue('f6_rates', 'f6_rates', { schedule, name: 'City Power schedule', workspaceId: workspace },
    { approved: false, private: true, bytes: schedule.length, sourceVersion: workspace });
  await rates.queue.tick();
  expect(sent).not.toHaveBeenCalled();
});
