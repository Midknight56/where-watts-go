import type { VNode } from 'preact';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { boot, openGate, stop, until } from './boot';
import { t } from '../../../src/app/strings';
import { Button } from '../../../src/ui/parts';
import { ReadModelMissing } from '../../../src/ui/modelCard';
import { AddThing } from '../../../src/screens/S04AddThing';
import { Hours } from '../../../src/screens/S06Hours';
import { Bills } from '../../../src/screens/S07Bills';
import { MeterLog } from '../../../src/screens/S10MeterLog';

const state = vi.hoisted(() => ({ mode: null as string | null, text: '' }));
vi.mock('preact/hooks', async importOriginal => ({
  ...await importOriginal<typeof import('preact/hooks')>(),
  useState(initial: unknown) {
    let value = typeof initial === 'function' ? initial() : initial;
    if (initial === null && state.mode !== null) {
      value = state.mode;
      state.mode = null;
    } else if (initial === '' && state.text) {
      value = state.text;
      state.text = '';
    }
    return [value, vi.fn()];
  },
  useEffect() {},
  useRef(current: unknown) { return { current }; },
}));

type Node = VNode<Record<string, unknown>>;
function nodes(value: unknown): Node[] {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !('props' in value)) return [];
  const node = value as Node;
  const children = node.type === ReadModelMissing
    ? ReadModelMissing({ onType: node.props.onType as () => void })
    : node.props.children;
  return [node, ...nodes(children)];
}

let core: Awaited<ReturnType<typeof boot>>;
beforeEach(async () => {
  core = await boot('&device=downloadable', { seedWorkspace: true });
  await core.app.repo.putThing({
    id: crypto.randomUUID(), at: '2026-10-31T00:00:00.000Z', name: 'TV', watts: 100,
    volts: null, amps: null, kwh_per_year: null, source: 'typed', side: 'none',
    quotes: {}, hours_per_day: 1, duty_percent: 100,
  }, 60);
});
afterEach(() => { state.mode = null; state.text = ''; return stop(core); });

function render(screen: () => unknown, mode: string | null = null, input = '') {
  state.mode = mode;
  state.text = input;
  return nodes(screen());
}

const button = (screen: Node[], key: string) =>
  screen.find(node => node.type === Button && node.props.children === t(key));
const card = (screen: Node[]) => screen.find(node => node.props['data-state'] === 'model-missing');

function expectManualAndDownload(screen: Node[]) {
  const children = nodes(card(screen));
  expect(children.some(node => node.props.children === t('gate.not_ready'))).toBe(true);
  expect(button(children, 'gate.type_it')).toBeDefined();
  expect(button(children, 'gate.get')).toBeDefined();
  expect(button(children, 'gate.use_cloud')).toBeUndefined();
  expect(core.app.demo!.state).toBe('downloadable');
}

it('keeps the ordinary label read when cloud is open and shows typing when it is closed', async () => {
  const label = 'A/C rated input 1,350 W';
  const before = render(AddThing, 'type', label);
  expect(button(before, 'label_photo')).toBeUndefined();
  expect(button(before, 'read_label')).toBeUndefined();
  expectManualAndDownload(before);
  await openGate(core);
  const after = render(AddThing, 'type', label);
  const read = button(after, 'read_label');
  expect(read?.props.disabled).toBe(false);
  expect(card(after)).toBeUndefined();
  const answer = { watts: { value: 1350, quote: label }, volts: null, amps: null, kwh_per_year: null };
  core.app.demo!.scripts.push({ match: label, steps: [{ text: JSON.stringify(answer) }] });
  (read!.props.onClick as () => void)();
  await until(() => !!core.app.state.ask);
  const ask = core.app.state.ask!;
  expect(ask.desc.feature).toBe('f2_label');
  expect(ask.desc.text).toContain(label);
  expect(core.app.demo!.calls).toHaveLength(0);
  ask.resolve('send');
  await until(() => core.app.demo!.calls.length === 1);
});

it('keeps the hours read and its field tied to the original cloud path', async () => {
  const hours = () => Hours({});
  const before = render(hours, null, 'TV 4 hours');
  expect(button(before, 'read_hours')).toBeUndefined();
  expect(before.some(node => node.type === 'textarea' && node.props.id === 'hours-line')).toBe(false);
  expectManualAndDownload(before);
  await openGate(core);
  const after = render(hours, null, 'TV 4 hours');
  expect(button(after, 'read_hours')?.props.disabled).toBe(false);
  expect(card(after)).toBeUndefined();
});

it('keeps bills device-only even with cloud open', async () => {
  await openGate(core);
  const screen = render(Bills, 'paste');
  expect(button(screen, 'label_photo')).toBeUndefined();
  expect(button(screen, 'read_bill')).toBeUndefined();
  expect(screen.some(node => node.type === 'textarea' && node.props.id === 'bill-text')).toBe(true);
  expectManualAndDownload(screen);
});

it('keeps the meter camera tied to the original cloud path and downloads only on a tap', async () => {
  const before = render(MeterLog);
  expect(button(before, 'meter_snap')).toBeUndefined();
  expectManualAndDownload(before);
  await openGate(core);
  const after = render(MeterLog);
  expect(button(after, 'meter_snap')?.props.disabled).toBe(false);
  expect(card(after)).toBeUndefined();
  await (button(nodes(card(before)), 'gate.get')!.props.onClick as () => Promise<void>)();
  expect(core.app.demo!.state).toBe('available');
  expect(core.app.demo!.calls).toHaveLength(0);
});
