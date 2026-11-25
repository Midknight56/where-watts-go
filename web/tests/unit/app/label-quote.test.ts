// Chrome's model sometimes quotes words without the number ("A/C rated input" on the live site, 25 Nov 2026), and the
// label check refuses that value, so the read came back empty. The app asks the model once more, naming the rule. The
// check itself is unchanged: a quote without its number is still refused.
import { afterEach, describe, expect, it } from 'vitest';
import { boot } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => core?.app.hybrid.queue.stop());

const answer = (value: number, quote: string) =>
  JSON.stringify({ watts: { value, quote }, volts: null, amps: null, kwh_per_year: null });

async function read(label: string, ...texts: string[]) {
  core = await boot('&device=available', { seedWorkspace: true });
  core.app.demo!.scripts.push({ match: '', steps: texts.map(text => ({ text })) });
  const { readLabel } = await import('../../../src/logic/label');
  const out = await readLabel(core.app.hybrid.router, label, { mode: 'ONLY_ON_DEVICE' });
  return { watts: out.facts.watts?.value ?? null, refused: out.refused, side: out.side };
}

describe('a quote without its number is asked for once more', () => {
  it('the lamp', async () => {
    expect(await read('Lamp rated 7.5 W', answer(7.5, 'Lamp rated'), answer(7.5, '7.5 W')))
      .toEqual({ watts: 7.5, refused: [], side: 'device' });
  });
  it('the answer the live site gave for the A/C', async () => {
    expect(await read('A/C rated input 1,350 W', answer(1350, 'A/C rated input'), answer(1350, 'A/C rated input 1,350 W')))
      .toEqual({ watts: 1350, refused: [], side: 'device' });
  });
  it('twice without the number stays refused, and keeps what did pass', async () => {
    const bad = JSON.stringify({ watts: { value: 7.5, quote: 'Lamp rated' }, volts: { value: 120, quote: '120 V' }, amps: null, kwh_per_year: null });
    core = await boot('&device=available', { seedWorkspace: true });
    core.app.demo!.scripts.push({ match: '', steps: [{ text: bad }, { text: bad }] });
    const { readLabel } = await import('../../../src/logic/label');
    const out = await readLabel(core.app.hybrid.router, 'Lamp rated 7.5 W 120 V', { mode: 'ONLY_ON_DEVICE' });
    expect([out.facts.watts, out.facts.volts?.value, out.refused, out.side]).toEqual([null, 120, ['watts'], 'device']);
  });
});
