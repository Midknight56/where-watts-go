import { expect, it, vi } from 'vitest';
import type { Router } from '@kit';
import { readHours, writeCuts, writeProviderNote } from '../../../src/logic/requests';

const words = 'This device could not read it. Try again or type it.';
const opts = { mode: 'ONLY_ON_DEVICE' } as const;

function timedOut(feature: string, afterRetry = false) {
  const runChecked = vi.fn().mockResolvedValue({
    ok: false, tries: afterRetry ? 2 : 1, reason: 'timeout', source: 'device',
    ...(afterRetry ? {} : { failure: 'timeout' }),
  });
  const router = { runChecked } as unknown as Router;
  const message = vi.fn();
  return { router, message, check: () => {
    expect(runChecked.mock.calls.map(([id]) => id)).toEqual([feature]);
    expect(message).toHaveBeenCalledWith(words);
  } };
}

it('reports a device timeout when reading hours', async () => {
  const { router, message, check } = timedOut('f3_hours');
  const result = await readHours(router, 'Fridge 10 hours', ['Fridge'], opts, message);
  expect(result.matched).toEqual([]);
  check();
});

it('reports a device timeout when writing cut advice', async () => {
  const { router, message, check } = timedOut('f7_cuts', true);
  await expect(writeCuts(router, ['Fridge'], opts, undefined, message)).resolves.toEqual([]);
  check();
});

it('reports a device timeout when writing a provider note', async () => {
  const { router, message, check } = timedOut('f8_note');
  await expect(writeProviderNote(router, 'estimated', opts, undefined, message)).resolves.toBeNull();
  check();
});
