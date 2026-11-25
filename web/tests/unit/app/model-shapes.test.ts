// Phone models wrap their JSON in a code fence, sometimes with words around it, and answer a bare list where the shape
// wants an object with one list. Each read takes these shapes; the shape check and the app's checks still run.
import { afterEach, describe, expect, it } from 'vitest';
import { boot } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => core?.app.hybrid.queue.stop());

const wrapped = (value: unknown) => 'Here is the answer:\n```json\n' + JSON.stringify(value) + '\n```';
async function answer(text: string) {
  core = await boot('&device=available', { seedWorkspace: true });
  core.app.demo!.scripts.push({ match: '', steps: [{ text }] });
  return core.app.hybrid.router;
}
const device = { mode: 'ONLY_ON_DEVICE' as const };

describe('real phone answer shapes are read', () => {
  it('a label in a fence with words around it', async () => {
    const router = await answer(wrapped({ watts: { value: 7.5, quote: 'Lamp rated 7.5 W' }, volts: null, amps: null, kwh_per_year: null }));
    const { readLabel } = await import('../../../src/logic/label');
    expect((await readLabel(router, 'Lamp rated 7.5 W', device)).facts.watts?.value).toBe(7.5);
  });
  it('hours as a bare list', async () => {
    const router = await answer('[{"thing_name":"Fridge","hours_per_day":10}]');
    const { readHours } = await import('../../../src/logic/requests');
    const out = await readHours(router, 'fridge 10 hours', ['Fridge'], device);
    expect(out.matched.map((m) => m.thing_name)).toEqual(['Fridge']);
  });
  it('cut lines as a bare list in a fence', async () => {
    const text = 'Run it {{HOURS}} hours a day instead of {{HOURS_NOW}} to save {{SAVE_KWH}} and {{SAVE_MONEY}}.';
    const router = await answer('```json\n[{"thing_name":"Fridge","text":"' + text + '"}]\n```');
    const { writeCuts } = await import('../../../src/logic/requests');
    expect(await writeCuts(router, ['Fridge'], device)).toEqual([{ thing_name: 'Fridge', text }]);
  });
  it('a provider note in a fence with words around it', async () => {
    const body = 'Hello,\n\nPlease check the bill dated {{BILL_DATE}} for account {{ACCOUNT}}.\n\n{{READINGS_TABLE}}\n\nThank you,\n{{NAME}}';
    const router = await answer(wrapped({ subject: 'Please check my bill', body }));
    const { writeProviderNote } = await import('../../../src/logic/requests');
    expect(await writeProviderNote(router, 'estimated', device)).toEqual({ subject: 'Please check my bill', body });
  });
  it('a bad value in a fence is still refused', async () => {
    const router = await answer(wrapped({ watts: { value: 'seven', quote: 'Lamp rated 7.5 W' }, volts: null, amps: null, kwh_per_year: null }));
    const { readLabel } = await import('../../../src/logic/label');
    expect((await readLabel(router, 'Lamp rated 7.5 W', device)).facts.watts ?? null).toBeNull();
  });
});
