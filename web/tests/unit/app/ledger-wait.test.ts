import { afterEach, expect, it, vi } from 'vitest';
import type { ComponentChildren, VNode } from 'preact';
import type { Job } from '@kit';
import { Ledger } from '../../../src/screens/S22Ledger';
import { boot, stop } from './boot';

vi.mock('preact/hooks', async importOriginal => ({
  ...await importOriginal<typeof import('preact/hooks')>(),
  useState: (initial: unknown) => [initial, () => {}],
  useEffect: () => {},
}));
vi.mock('../../../src/ui/theme', () => ({ matches: () => false }));

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => { await stop(core); });

function textOf(node: ComponentChildren): string {
  if (Array.isArray(node)) return node.map(textOf).join(' ');
  if (typeof node === 'string') return node;
  return node && typeof node === 'object' && 'props' in node
    ? textOf((node as VNode<{ children?: ComponentChildren }>).props.children) : '';
}

it.each([
  [false, false, 'Waiting for signal'],
  [true, false, 'Still waiting for sign in.'],
  [true, true, 'Waiting for the cloud.'],
] as const)('explains a waiting ledger job while online=%s and signed in=%s', async (online, signedIn, message) => {
  core = await boot('');
  core.app.fb = { kit: { currentUser: () => signedIn ? { uid: 'user' } : null } } as never;
  core.set({ online, jobs: [{
    id: 'waiting-job', feature: 'model_test', status: 'waiting', nextTryAt: null,
    lastError: 'offline', deviceId: core.app.state.prefs.device_id, updatedAt: Date.now(),
  } as Job] });
  const text = textOf(Ledger());
  expect(text).toContain(message);
  if (online) expect(text).not.toContain('Waiting for signal');
});
