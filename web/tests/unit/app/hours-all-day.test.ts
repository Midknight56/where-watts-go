// "fridge runs all day" is 24 hours, whatever the model made of it (a phone's model gave 1 on 25 Nov 2026).
import { afterEach, expect, it } from 'vitest';
import { boot } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => core?.app.hybrid.queue.stop());

it('reads a thing that runs all day as 24 hours', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  core.app.demo!.scripts.push({ match: '', steps: [{ text: '{"items":[{"thing_name":"Fridge","hours_per_day":1}]}' }] });
  const { readHours } = await import('../../../src/logic/requests');
  const out = await readHours(core.app.hybrid.router, 'fridge runs all day', ['Fridge'], { mode: 'ONLY_ON_DEVICE' });
  expect(out.matched).toEqual([{ thing_name: 'Fridge', hours_per_day: 24 }]);
});

it('takes no number for a thing that runs all night: it is asked for', async () => {
  core = await boot('&device=available', { seedWorkspace: true });
  core.app.demo!.scripts.push({ match: '', steps: [{ text: '{"items":[{"thing_name":"Fridge","hours_per_day":24}]}' }] });
  const { readHours } = await import('../../../src/logic/requests');
  const out = await readHours(core.app.hybrid.router, 'fridge runs all night', ['Fridge'], { mode: 'ONLY_ON_DEVICE' });
  expect([out.matched, out.pick, out.unread]).toEqual([[], [], ['Fridge']]);
});
