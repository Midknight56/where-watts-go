import { expect, it } from 'vitest';
import { createRepo, workspacePath } from '../../src/data/repo';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { recordChange, replay, writeTables } from '../../src/data/journal';
import { createMemoryRemote, type DomainRow } from '../../src/data/syncRemote';

const ids = [
  '00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000002',
  '00000000-0000-4000-8000-000000000003', '00000000-0000-4000-8000-000000000004',
  '00000000-0000-4000-8000-000000000005', '00000000-0000-4000-8000-000000000006',
];
const bill = {
  id: ids[5]!, period_start: '2026-10-01', period_end: '2026-10-31',
  kwh_billed: 400, total_amount: 15000, fixed_charges: null,
  reading_kind: 'read' as const, prev_reading: 600, curr_reading: 1000, quotes: {}, split: null,
};
const things = [
  { name: 'A/C', watts: 1350, hours_per_day: 8, duty_percent: 50 },
  { name: 'Fridge', watts: 100, hours_per_day: 24, duty_percent: 100 },
  { name: 'Fan', watts: 100, hours_per_day: 8, duty_percent: 100 },
  { name: 'TV', watts: 200, hours_per_day: 4, duty_percent: 100 },
  { name: 'Light', watts: 100, hours_per_day: 12, duty_percent: 100 },
].map((thing, index) => ({
  ...thing, id: ids[index]!, volts: null, amps: null, kwh_per_year: null, quotes: {},
  source: 'typed' as const, side: 'none' as const, at: '2026-10-01T15:00:00Z', photo_local_id: null,
}));

it('rebuilds the stored split after a pull and keeps it and the photo out of the cloud body', async () => {
  const remote = createMemoryRemote();
  const store = createMemoryOwnerStore('local/watts-derived');
  const repo = createRepo({ store });
  const workspace = await repo.createWorkspace({ name: 'Home', currency: 'USD' });
  const root = workspacePath(workspace.id);
  const path = root + '/bills/' + bill.id;
  const { splitBill } = await import('@shared/logic/watts');
  const split = splitBill([things[0]!], bill);
  await store.tx([...writeTables], async tx => {
    await recordChange(store, tx, root + '/things/' + things[0]!.id, things[0]!);
    await recordChange(store, tx, path, { ...bill, split, photo_local_id: 'local-photo' });
  });

  await expect(replay(store, remote, { canSync: () => true })).resolves.toMatchObject({ sent: 3 });
  expect(await remote.read(path)).toEqual(bill);

  const restored = createMemoryOwnerStore('local/watts-derived-restore');
  const second = createRepo({ store: restored });
  await second.pullTree((await remote.tree('test-account'))!);
  expect(await restored.get('records', path)).toMatchObject({ split });
});

it('accepts a bill at its workspace journal path', async () => {
  const store = createMemoryOwnerStore('local/watts-path');
  const path = workspacePath(ids[0]!) + '/bills/' + bill.id;
  await expect(store.tx([...writeTables], tx => recordChange(store, tx, path, bill))).resolves.toBeUndefined();
});

it('pulls the same split from the remote without sending a split', async () => {
  const remote = createMemoryRemote();
  const local = createMemoryOwnerStore('local/watts-first');
  const repo = createRepo({ store: local });
  const workspace = await repo.createWorkspace({ name: 'Home', currency: 'USD' });
  for (const thing of things) await repo.putThing(thing);
  await repo.putBill(bill);
  await expect(replay(local, remote, { canSync: () => true })).resolves.toMatchObject({ sent: 7, denied: 0, conflicts: 0 });
  expect(await remote.read(workspacePath(workspace.id) + '/bills/' + bill.id)).toMatchObject({ split: null });

  const second = createRepo({ store: createMemoryOwnerStore('local/watts-second') });
  await second.pullWorkspace(remote, 'test-account');
  const { billView } = await import('../../src/logic/watts');
  const firstView = billView(repo.snap().things, repo.snap().bills[0]!, 'USD');
  const secondView = billView(second.snap().things, second.snap().bills[0]!, 'USD');
  expect(secondView.split.slices).toEqual(firstView.split.slices);
  expect(secondView.headline).toBe('The A/C is $61 of your $150.');
});


it('keeps a new local record when a remote read finishes after its upload', async () => {
  const remote = createMemoryRemote();
  const store = createMemoryOwnerStore('local/watts-stale-read');
  const repo = createRepo({ store });
  await repo.createWorkspace({ name: 'Home', currency: 'USD' });
  await replay(store, remote, { canSync: () => true });
  await repo.putThing(things[0]!);

  let startRead!: () => void;
  const readStarted = new Promise<void>(resolve => { startRead = resolve; });
  let finishRead!: (items: DomainRow[]) => void;
  const delayedAnswer = new Promise<DomainRow[]>(resolve => { finishRead = resolve; });
  const pull = repo.pullChildren({
    ...remote,
    children: () => {
      startRead();
      return delayedAnswer;
    },
  });
  await readStarted;
  await replay(store, remote, { canSync: () => true });
  finishRead([]);
  await pull;

  expect(repo.snap().things.map(row => row.id)).toEqual([things[0]!.id]);
});
