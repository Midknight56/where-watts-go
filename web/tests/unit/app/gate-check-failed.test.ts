import type { VNode } from 'preact';
import type { GateState } from '@kit';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { boot, openGate, stop, until } from './boot';
import { t } from '../../../src/app/strings';
import { Hours } from '../../../src/screens/S06Hours';
import { ModelScreen } from '../../../src/screens/S20Model';
import { ModelMissing, ReadModelMissing } from '../../../src/ui/modelCard';
import { Button } from '../../../src/ui/parts';

const hooks = vi.hoisted(() => ({ index: 0, values: new Map<number, unknown>() }));
vi.mock('preact/hooks', async importOriginal => ({
  ...await importOriginal<typeof import('preact/hooks')>(),
  useState(initial: unknown) {
    const index = hooks.index++;
    const value = hooks.values.has(index) ? hooks.values.get(index) : initial;
    return [value, (next: unknown) => hooks.values.set(index, next)];
  },
  useEffect() {},
}));

type Node = VNode<Record<string, unknown>>;
function nodes(value: unknown): Node[] {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !('props' in value)) return [];
  const node = value as Node;
  return [node, ...nodes(node.props.children)];
}

function render(screen: () => unknown) {
  hooks.index = 0;
  return nodes(screen());
}

const button = (screen: Node[], key: string) =>
  screen.find(node => node.type === Button && node.props.children === t(key));
const line = 'Could not check the on device model. Try again.';
const failed = { kind: 'error', reason: 'check_failed', message: 'Status timed out', timedOut: true } satisfies GateState;

let core: Awaited<ReturnType<typeof boot>>;
beforeEach(async () => { core = await boot('', { seedWorkspace: true }); });
afterEach(async () => {
  hooks.values.clear();
  vi.restoreAllMocks();
  await stop(core);
});

it('uses one heading on the failed-check card and keeps Type and Cloud usable', async () => {
  await openGate(core);
  core.set({ gate: failed });
  const onType = vi.fn();
  const onCloud = vi.fn();
  const screen = render(() => ModelMissing({ onType, onCloud }));
  expect(screen.find(node => node.type === 'strong')?.props.children).toBe(line);
  expect(screen.some(node => node.type === 'span')).toBe(false);
  (button(screen, 'gate.type_it')!.props.onClick as () => void)();
  (button(screen, 'gate.use_cloud')!.props.onClick as () => void)();
  expect(onType).toHaveBeenCalledOnce();
  expect(onCloud).toHaveBeenCalledOnce();
});

it('offers Check again after a failed check and says still none only after a definite missing result', async () => {
  core.set({ gate: failed });
  const refresh = vi.spyOn(core.app.hybrid.gate, 'refresh').mockResolvedValue(failed);
  let screen = render(ModelScreen);
  expect(screen.find(node => node.props['data-gate'] === 'error')).toBeDefined();
  const check = button(screen, 'gate.check')!.props.onClick as () => Promise<void>;
  await check();
  screen = render(ModelScreen);
  expect(screen.some(node => node.props['data-line'] === 'still-none')).toBe(false);
  expect(screen.find(node => node.props['data-live'] === 'gate-check')?.props.children).toBe('');
  expect(screen.find(node => node.props.id === 'gate-words')?.props.children).toBe(line);

  const missing = { kind: 'unavailable' } as const;
  refresh.mockResolvedValue(missing);
  await check();
  core.set({ gate: missing });
  screen = render(ModelScreen);
  expect(screen.find(node => node.props['data-line'] === 'still-none')?.props.children).toBe(t('model_still_none'));
  expect(refresh).toHaveBeenCalledTimes(2);
});

it('keeps the cloud hours read available and gives the failed-check line with Type when cloud help is off', async () => {
  await core.app.repo.putThing({
    id: crypto.randomUUID(), at: '2026-10-31T00:00:00.000Z', name: 'TV', watts: 100,
    volts: null, amps: null, kwh_per_year: null, source: 'typed', side: 'none',
    quotes: {}, hours_per_day: 1, duty_percent: 100,
  }, 60);
  await openGate(core);
  core.set({ gate: failed });
  const screen = render(() => Hours({}));
  const field = screen.find(node => node.type === 'textarea' && node.props.id === 'hours-line')!;
  (field.props.oninput as (e: { currentTarget: { value: string } }) => void)({ currentTarget: { value: 'TV 4 hours' } });
  const withCloud = render(() => Hours({}));
  const read = button(withCloud, 'read_hours')!;
  expect(read.props.disabled).toBe(false);
  expect(withCloud.some(node => node.type === ReadModelMissing)).toBe(false);
  core.app.demo!.scripts.push({ match: 'TV 4 hours', steps: [{ text: '{"items":[{"thing_name":"TV","hours_per_day":4}]}' }] });
  (read.props.onClick as () => void)();
  await until(() => !!core.app.state.ask);
  const ask = core.app.state.ask!;
  expect(ask.desc.feature).toBe('f3_hours');
  expect(core.app.demo!.calls).toHaveLength(0);
  ask.resolve('send');
  await until(() => core.app.demo!.calls.length === 1);

  await core.saveConsent({ cloud_help_on: false });
  const withoutCloud = render(() => Hours({}));
  expect(button(withoutCloud, 'read_hours')).toBeUndefined();
  const readCard = withoutCloud.find(node => node.type === ReadModelMissing)!;
  const card = nodes(ReadModelMissing({ onType: readCard.props.onType as () => void }));
  expect(card.find(node => node.type === 'strong')?.props.children).toBe(line);
  expect(button(card, 'gate.type_it')).toBeDefined();
  expect(button(card, 'gate.get')).toBeUndefined();
  expect(button(card, 'gate.use_cloud')).toBeUndefined();
});
