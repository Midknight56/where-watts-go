import { afterEach, expect, it, vi } from 'vitest';
import { cardId } from '@shared/logic/cardId';
import { boot, stop } from './boot';
import * as coreModule from '../../../src/app/core';
import { rateQueue } from '../../../src/logic/requests';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => { await stop(core); vi.restoreAllMocks(); });

it('stores deterministic ids and does not add cards on a second read of the same schedule', async () => {
  core = await boot('', { seedWorkspace: true });
  const app = core.app;
  vi.spyOn(coreModule, 'cloudOpen').mockReturnValue(true);
  app.state.online = true;
  app.state.consent = { ...app.state.consent, text_features: ['f6_rates'] };
  const schedule = 'Energy rate is 14.2 cents per kWh.';
  const source = 'City Power schedule';
  const card = { topic: 'energy_rate' as const, quote: '14.2 cents per kWh' };
  app.hybrid.router.runChecked = vi.fn().mockResolvedValue({ ok: true, value: { cards: [card, card] }, source: 'cloud' }) as never;

  const rates = rateQueue()!;
  rates.queue.start();
  async function read() {
    const job = await rates.queue.enqueue('f6_rates', 'f6_rates', {
      schedule, name: source, workspaceId: app.repo.snap().workspace!.id,
    }, { approved: true, private: true, bytes: schedule.length, sourceVersion: app.repo.snap().workspace!.id });
    await rates.queue.tick();
    return job;
  }
  await read();
  expect(app.repo.snap().cards).toEqual([{
    ...card, id: cardId(source, card.topic, card.quote), source_name: source,
  }]);
  await read();
  expect(app.repo.snap().cards).toHaveLength(1);
  expect(app.repo.snap().cards[0]?.id).toBe(cardId(source, card.topic, card.quote));
}
);