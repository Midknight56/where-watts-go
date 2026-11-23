import { canonical, recordChange, validSyncPayload, writeTables, type Change } from './journal';
import type { OwnerStore, Tx } from './ownerStore';
import { isDomainCollection, isWorkspaceRecord, type DomainCollection } from './schemas';
import type { DomainRow, TreeRemote } from './syncRemote';
import { billSyncRecord } from '@shared/logic/billCheck';
import { meterUse, periodDays, type Reading, type ThingUse } from '@shared/logic/watts';
import deviceOnly from '@shared/tables/device_only.json';

export interface Workspace extends Record<string, unknown> {
  id: string;
  schema_version: 1;
  name: string;
  revision: number;
  created_at: string;
  updated_at: string;
}

export interface JobDoc extends Record<string, unknown> {
  id: string;
  schema_version: 1;
  kind: string;
  state: 'queued' | 'running' | 'waiting_quota' | 'paused' | 'done' | 'failed' | 'cancelled';
  device_id: string;
  payload_ref: string;
  payload_bytes: number;
  attempts: number;
  model_index: number;
  next_try_at: string | null;
  last_error: string | null;
  created_at: string;
  updated_at: string;
}

export interface Snapshot { workspace: Workspace | null; jobs: JobDoc[] }

export interface Thing extends ThingUse, Record<string, unknown> {
  id: string;
  name: string;
  quotes: Partial<Record<'watts' | 'volts' | 'amps' | 'kwh_per_year', string>>;
  source: 'label' | 'typed' | 'typical';
  side: 'device' | 'cloud' | 'none';
  at: string;
}

export type Bill = ReturnType<typeof billSyncRecord>;
export type BillDetails = Partial<Record<(typeof deviceOnly)[number], unknown>> & {
  account_number?: string; customer_name?: string; service_address?: string;
};
export interface MeterReading extends Reading, Record<string, unknown> {
  id: string;
  source: 'photo' | 'typed';
}
export interface RateCard extends Record<string, unknown> {
  id: string;
  topic: 'energy_rate' | 'fixed_charge' | 'tier' | 'time_of_use' | 'tax' | 'other';
  quote: string;
  source_name: string;
}

interface DomainSnapshot extends Snapshot {
  things: Thing[];
  bills: Bill[];
  readings: MeterReading[];
  cards: RateCard[];
}

export const workspacePath = (id: string) => 'workspaces/' + id;
const isWorkspace = (key: string) => /^workspaces\/[^/]+$/.test(key);
export const workspaceName = (name: string) => Array.from(name.trim()).slice(0, 60).join('');

export class WorkspaceExistsError extends Error {}
export class LoadError extends Error {
  constructor(readonly cause: unknown) { super('Saved workspace could not be read'); }
}

export function createRepo({ store, now = () => new Date().toISOString(), id = () => crypto.randomUUID(), onWrite }: {
  store: OwnerStore;
  now?: () => string;
  id?: () => string;
  onWrite?: () => void;
}) {
  let snapshot: DomainSnapshot = { workspace: null, jobs: [], things: [], bills: [], readings: [], cards: [] };
  const subscribers = new Set<(value: DomainSnapshot) => void>();

  async function load() {
    try {
      const records = await store.all<Record<string, unknown>>('records');
      const workspace = records.find(({ key }) => isWorkspace(key))?.value as Workspace | undefined;
      if (workspace !== undefined && !isWorkspaceRecord(workspace)) throw new Error('Invalid workspace record');
      const prefix = workspace ? workspacePath(workspace.id) + '/' : '';
      const list = <T>(kind: DomainCollection | 'jobs') => workspace
        ? records.filter(({ key }) => key.startsWith(prefix + kind + '/')).map(({ key, value }) => {
          if (!validSyncPayload(key, value)) throw new Error('Invalid child record');
          return value as T;
        }) : [];
      snapshot = {
        workspace: workspace ?? null, jobs: list<JobDoc>('jobs'),
        things: list<Thing>('things').sort((a, b) => a.at.localeCompare(b.at) || a.id.localeCompare(b.id)),
        bills: list<Bill>('bills').sort((a, b) => b.period_end.localeCompare(a.period_end) || b.id.localeCompare(a.id)),
        readings: list<MeterReading>('readings').sort((a, b) => b.at.localeCompare(a.at)),
        cards: list<RateCard>('cards'),
      };
    } catch (error) {
      throw new LoadError(error);
    }
    for (const fn of subscribers) fn(snapshot);
  }

  const root = async (tx: Tx) => (await tx.keys('records')).find(isWorkspace);
  async function write<T>(fn: (tx: Tx) => Promise<T>) {
    const result = await store.tx([...writeTables, 'private'], fn);
    await load();
    onWrite?.();
    return result;
  }

  async function putChild(tx: Tx, path: string, kind: DomainCollection, record: Record<string, unknown>) {
    const child = path + '/' + kind + '/' + String(record.id);
    const next = Object.fromEntries(Object.entries(record).filter(([key]) => !deviceOnly.includes(key)));
    const local = Object.fromEntries(Object.entries(record).filter(([key]) => deviceOnly.includes(key)));
    if (Object.keys(local).length) tx.put('private', child, local);
    const previous = await tx.get('records', child);
    if (canonical(previous ?? null) === canonical(next)) return;
    // Child schemas contain no synced revision. The journal uses the previous record's hash on replay.
    tx.put('meta', child, ((await tx.get<number>('meta', child)) ?? 0) + 1);
    await recordChange(store, tx, child, next);
  }

  async function importChildren(workspace: Workspace, rows: DomainRow[], baseline?: Map<string, string | null>) {
    const path = workspacePath(workspace.id);
    await store.tx(['records', 'changes'], async tx => {
      const current = await root(tx);
      if (current && current !== path || !current && baseline) return;
      const pending = new Set(await Promise.all((await tx.keys('changes')).map(async key =>
        (await tx.get<Change>('changes', key))?.path)));
      if (pending.has(path)) return;
      if (!current) tx.put('records', path, workspace);
      const unchanged = async (child: string) => !pending.has(child) && (!baseline ||
        baseline.get(child) !== null && baseline.get(child) === (await tx.get('records', child).then(value => value === undefined ? undefined : canonical(value))));
      for (const { path: child, value } of rows) {
        if (!child.startsWith(path + '/') || !isDomainCollection(child.split('/')[2])
          || !validSyncPayload(child, value)) throw new Error('Invalid remote child');
        if (await unchanged(child)) tx.put('records', child, value);
      }
      if (baseline) {
        const remotePaths = new Set(rows.map(row => row.path));
        for (const child of baseline.keys()) {
          if (!remotePaths.has(child) && await unchanged(child)) tx.del('records', child);
        }
      }
    });
    await load();
  }

  let pulling: Promise<void> | undefined;
  return {
    load,
    snap: () => snapshot,
    subscribe(fn: (value: DomainSnapshot) => void) {
      subscribers.add(fn);
      return () => subscribers.delete(fn);
    },
    createWorkspace<T extends { name: string }>(fields: T) {
      return write(async (tx) => {
        if (await root(tx)) throw new WorkspaceExistsError();
        const name = workspaceName(fields.name);
        if (!name) throw new Error('Workspace name is required');
        const timestamp = now();
        const workspace: Workspace = { ...fields, id: id(), schema_version: 1, name, revision: 1, created_at: timestamp, updated_at: timestamp };
        await recordChange(store, tx, workspacePath(workspace.id), workspace);
        return workspace;
      });
    },
    updateWorkspace<T extends { name: string }>(fields: T) {
      return write(async (tx) => {
        const path = await root(tx);
        if (!path) return;
        const name = workspaceName(fields.name);
        if (!name) throw new Error('Workspace name is required');
        const previous = (await tx.get<Workspace>('records', path))!;
        if (previous.revision >= 1_000_000) throw new Error('Workspace revision limit reached');
        const next = {
          ...previous, ...fields, id: previous.id, schema_version: previous.schema_version,
          name, revision: previous.revision + 1, created_at: previous.created_at, updated_at: now(),
        };
        await recordChange(store, tx, path, next);
        return next;
      });
    },
    deleteWorkspace() {
      return write(async (tx) => {
        const path = await root(tx);
        if (!path) return;
        for (const key of await tx.keys('records')) {
          if (!key.startsWith(path + '/')) continue;
          await recordChange(store, tx, key, null);
          tx.del('private', key);
          tx.del('meta', key);
        }
        await recordChange(store, tx, path, null);
      });
    },
    putJob(job: JobDoc) {
      return write(async (tx) => {
        const path = await root(tx);
        if (path) await recordChange(store, tx, path + '/jobs/' + job.id, job);
      });
    },
    putThing(thing: Thing, limit = 60) {
      return write(async tx => {
        const path = await root(tx);
        if (!path) throw new Error('No workspace');
        const prefix = path + '/things/';
        const keys = await tx.keys('records');
        if (!keys.includes(prefix + thing.id) && keys.filter(key => key.startsWith(prefix)).length >= limit) return false;
        await putChild(tx, path, 'things', thing);
        return true;
      });
    },
    updateUsage(field: 'hours_per_day' | 'duty_percent', values: Record<string, number>) {
      return write(async tx => {
        const path = await root(tx);
        if (!path) throw new Error('No workspace');
        for (const [id, value] of Object.entries(values)) {
          const previous = await tx.get<Thing>('records', path + '/things/' + id);
          if (previous && previous[field] !== value) await putChild(tx, path, 'things', { ...previous, [field]: value });
        }
      });
    },
    cutStatus(billId: string) {
      return store.get<string[]>('private', 'cut-status/' + billId).then(value => value ?? []);
    },
    toggleCut(billId: string, thingId: string) {
      return store.tx(['private'], async tx => {
        const key = 'cut-status/' + billId;
        const previous = await tx.get<string[]>('private', key) ?? [];
        const next = previous.includes(thingId) ? previous.filter(id => id !== thingId) : [...previous, thingId];
        tx.put('private', key, next);
        return next;
      });
    },
    putBill(bill: Bill & BillDetails) {
      return write(async tx => {
        const path = await root(tx);
        if (!path || periodDays(bill.period_start, bill.period_end) === null) throw new Error('Invalid bill');
        const safe = billSyncRecord(bill.id, { ...bill, quotes: {} }, null);
        const details = Object.fromEntries(deviceOnly.filter(key => key in bill).map(key => [key, bill[key]]));
        await putChild(tx, path, 'bills', { ...safe, ...details });
      });
    },
    billDetails(id: string) {
      const ws = snapshot.workspace;
      return ws ? store.get<BillDetails>('private', workspacePath(ws.id) + '/bills/' + id) : Promise.resolve(undefined);
    },
    putReading(reading: MeterReading) {
      return write(async tx => {
        const path = await root(tx);
        if (!path) throw new Error('No workspace');
        const previous = await Promise.all((await tx.keys('records')).filter(key => key.startsWith(path + '/readings/'))
          .map(key => tx.get<MeterReading>('records', key)));
        const last = previous.filter(row => row !== undefined).sort((a, b) => b.at.localeCompare(a.at))[0] ?? null;
        const result = meterUse(reading, last);
        if (result.ok) await putChild(tx, path, 'readings', reading);
        return result;
      });
    },
    putCards(cards: RateCard[], workspaceId: string) {
      return write(async tx => {
        const path = await root(tx);
        if (path !== workspacePath(workspaceId)) return;
        for (const card of cards) await putChild(tx, path, 'cards', card);
      });
    },
    async seedWattsDemo() {
      if (!(import.meta.env.DEV || import.meta.env.MODE === 'e2e')) return;
      const { default: fixture } = await import('@shared/fixtures/logic/domain_records.json');
      await store.tx(['records', 'private'], async tx => {
        const path = await root(tx);
        if (!path || (await tx.keys('records')).some(key => key.startsWith(path + '/') && isDomainCollection(key.split('/')[2]))) return;
        for (const kind of ['things', 'bills', 'readings', 'cards'] as const) {
          const schema = { things: 'thing', bills: 'bill', readings: 'reading', cards: 'card' }[kind] + '.schema.json';
          const sample = fixture.cases.find(row => row.schema === schema)?.record;
          if (!sample || !('id' in sample)) throw new Error('Invalid demo data');
          const child = path + '/' + kind + '/' + sample.id;
          const record = Object.fromEntries(Object.entries(sample).filter(([key]) => !deviceOnly.includes(key)));
          if (kind === 'bills') {
            record.reading_kind = 'estimated';
            tx.put('private', child, {
              customer_name: 'SAMPLE CUSTOMER', account_number: 'DUMMY ACCOUNT', service_address: 'SAMPLE ADDRESS',
            });
          }
          if (!validSyncPayload(child, record)) throw new Error('Invalid demo data');
          tx.put('records', child, record);
        }
      });
      await load();
    },
    async pullWorkspace(remote: TreeRemote, uid: string) {
      const tree = await remote.tree(uid);
      if (tree) {
        if (!isWorkspaceRecord(tree.workspace)) throw new Error('Invalid workspace record');
        await importChildren(tree.workspace, tree.children ?? []);
      }
    },
    pullChildren(remote: TreeRemote) {
      if (pulling) return pulling;
      const ws = snapshot.workspace;
      if (!ws || !remote.children) return Promise.resolve();
      const prefix = workspacePath(ws.id) + '/';
      pulling = (async () => {
        const baseline = await store.tx(['records', 'changes'], async tx => {
          const local = new Map<string, string | null>();
          for (const key of await tx.keys('records')) {
            if (key.startsWith(prefix) && isDomainCollection(key.split('/')[2])) local.set(key, canonical(await tx.get('records', key)));
          }
          for (const key of await tx.keys('changes')) {
            const path = (await tx.get<Change>('changes', key))?.path;
            if (path?.startsWith(prefix)) local.set(path, null);
          }
          return local;
        });
        await importChildren(ws, await remote.children!(ws.id), baseline);
      })().finally(() => { pulling = undefined; });
      return pulling;
    },
  };
}

export type Repo = ReturnType<typeof createRepo>;
