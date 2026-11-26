import { afterEach, expect, it, vi } from 'vitest';
import type { Job } from '@kit';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
let stopRates: (() => void) | undefined;
afterEach(async () => {
  stopRates?.();
  await stop(core);
  vi.resetModules();
  vi.useRealTimers();
});

async function start(signInDelay?: number) {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  vi.useFakeTimers();
  let signedIn = false;
  const signIn = vi.fn(() => new Promise(resolve => {
    if (signInDelay !== undefined) setTimeout(() => { signedIn = true; resolve('signed_in'); }, signInDelay);
  }));
  core.app.fb = { kit: { currentUser: () => signedIn ? { uid: 'user' } : null, signInQuietly: signIn } } as never;
  core.app.demo!.scripts.push({ match: 'Energy rate', steps: [{ text: '{"cards":[]}', source: 'cloud' }] });
  const { rateQueue } = await import('../../../src/logic/requests');
  const { jobs, queue, ready } = rateQueue()!;
  stopRates = () => queue.stop();
  await ready;
  const workspaceId = core.app.repo.snap().workspace!.id;
  const schedule = 'Energy rate is 14.2 cents per kWh.';
  const history: Job[] = [];
  jobs.subscribe(rows => history.push(...rows));
  const job = await queue.enqueue('f6_rates', 'f6_rates', { schedule, name: '', workspaceId },
    { approved: true, private: true, bytes: schedule.length, sourceVersion: workspaceId });
  queue.start();
  await vi.advanceTimersByTimeAsync(0);
  expect(signIn).toHaveBeenCalledOnce();
  return { jobs, job, history, signIn };
}

it('returns an approved rate job to waiting and answers within three seconds of sign in', async () => {
  const { jobs, job, history, signIn } = await start(12_000);
  await vi.advanceTimersByTimeAsync(7999);
  expect(await jobs.get(job.id)).toMatchObject({ status: 'running' });
  await vi.advanceTimersByTimeAsync(1);
  expect(history).toContainEqual(expect.objectContaining({ status: 'waiting', lastError: 'offline', attempts: 0, nextTryAt: null }));
  expect(core.app.demo!.calls).toHaveLength(0);
  await vi.advanceTimersByTimeAsync(7000);
  expect(await jobs.get(job.id)).toMatchObject({ status: 'done', attempts: 0, result: { count: 0 } });
  expect(signIn).toHaveBeenCalledOnce();
});

it('keeps an approved rate job waiting without spending attempts when sign in hangs', async () => {
  const { jobs, job, history, signIn } = await start();
  await vi.advanceTimersByTimeAsync(8000);
  expect(await jobs.get(job.id)).toMatchObject({ status: 'waiting', lastError: 'offline', attempts: 0, claimedBy: null });
  await vi.advanceTimersByTimeAsync(24_000);
  expect(history.filter(row => row.lastError === 'offline' && row.status === 'waiting').length).toBeGreaterThan(1);
  expect(history.every(row => row.attempts === 0 && ['waiting', 'running'].includes(row.status))).toBe(true);
  expect(core.app.demo!.calls).toHaveLength(0);
  expect(signIn).toHaveBeenCalledOnce();
});
