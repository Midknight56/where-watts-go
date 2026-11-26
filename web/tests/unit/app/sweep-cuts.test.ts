import { afterEach, expect, it } from 'vitest';
import { boot, openGate, stop, answerAsks } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));
const names = ['A/C', 'Fridge', 'Fan', 'TV', 'Light', 'Kettle', 'Iron', 'Dryer'];
const tip = (thing_name: string, text = `Start with the ${thing_name}.`) => ({ thing_name, text });
const read = async (listed: string[], cuts: ReturnType<typeof tip>[], mode: 'ONLY_ON_DEVICE' | 'ONLY_IN_CLOUD' = 'ONLY_ON_DEVICE') => {
  core = await boot('&device=available');
  if (mode === 'ONLY_IN_CLOUD') {
    await openGate(core);
    answerAsks(core, 'send');
  }
  core.app.demo!.scripts.push({ match: '', steps: Array.from({ length: 2 }, () => ({ text: JSON.stringify({ cuts }) })) });
  const { writeCuts } = await import('../../../src/logic/requests');
  return writeCuts(core.app.hybrid.router, listed, { mode });
};

it('keeps only the first named thing from the recorded phone list', async () => {
  expect(await read(names, names.map(name => tip(name)))).toEqual([tip('A/C')]);
});

it('finds the first named thing even if its row comes later', async () => {
  expect(await read(['A/C', 'Fridge'], [tip('Fridge', 'Save 42.'), tip('A/C')])).toEqual([tip('A/C')]);
});

it('lets the exact name PlayStation 5 appear in the tip', async () => {
  expect(await read(['PlayStation 5'], [tip('PlayStation 5')])).toEqual([tip('PlayStation 5')]);
});

it.each([
  ['AC 12000 BTU', 'Start with the AC.'],
  ["My brother's upstairs window air conditioner 12000 BTU", 'Start with the My.'],
  ['PlayStation 5', 'Start with the PlayStation 5. Save 10.'],
])('refuses a changed tip for %s', async (name, text) => {
  expect(await read([name], [tip(name, text)])).toEqual([]);
});

it('refuses two answers for the first named thing', async () => {
  expect(await read(names, [tip('A/C'), tip('A/C', 'Save 42.')])).toEqual([]);
});

it('keeps the single-entry rule for cloud output', async () => {
  expect(await read(names, names.map(name => tip(name)), 'ONLY_IN_CLOUD')).toEqual([]);
  expect(core.app.demo!.calls.map(call => call.source)).toEqual(['cloud', 'cloud']);
});

it('still retries a cloud list once on the normal route', async () => {
  core = await boot('&device=available');
  await openGate(core);
  answerAsks(core, 'send');
  core.app.demo!.scripts.push({ match: '', steps: [
    { text: JSON.stringify({ cuts: names.map(name => tip(name)) }) },
    { text: JSON.stringify({ cuts: [tip('A/C')] }) },
  ] });
  const { writeCuts } = await import('../../../src/logic/requests');
  expect(await writeCuts(core.app.hybrid.router, names, {})).toEqual([tip('A/C')]);
  expect(core.app.demo!.calls.map(call => call.source)).toEqual(['cloud', 'cloud']);
});
