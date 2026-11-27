import { canonical, recordChange, writeTables, type Change } from './journal';
import type { OwnerStore, Tx } from './ownerStore';
import { childCollections, cloudBody, localPrivateFields, syncPath, validCloudRecord, type DomainRecord } from './schemas';
import { pulledRecord } from './domainPull';
import type { DomainRow, Tree, TreeRemote } from './syncRemote';
import { billSyncRecord } from '@shared/logic/billCheck';
import { meterUse, periodDays, splitBill, type Reading, type ThingUse } from '@shared/logic/watts';
import type deviceOnly from '@shared/tables/device_only.json';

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

export interface Thing extends ThingUse, DomainRecord {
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
export interface MeterReading extends Reading, DomainRecord {
  id: string;
  source: 'photo' | 'typed';
}
export interface RateCard extends DomainRecord {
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
const compareThings = (a: Thing, b: Thing) => a.at.localeCompare(b.at) || a.id.localeCompare(b.id);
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
  let nextLoad = 0;
  let publishedLoad = 0;
  let childPull = Promise.resolve();

  async function load() {
    const loadNumber = ++nextLoad;
    try {
      const records = await store.all<DomainRecord>('records');
      // A read started before a save can finish after the save has already published its records.
      if (loadNumber < publishedLoad) return;
      const saved = records.find(({ key }) => isWorkspace(key));
      const workspace = saved?.value as Workspace | undefined;
      if (saved && !validCloudRecord(saved.key, cloudBody(saved.key, saved.value))) throw new Error('Invalid workspace record');
      const prefix = workspace ? workspacePath(workspace.id) + '/' : '';
      const list = <T>(kind: string) => workspace
        ? records.filter(({ key }) => key.startsWith(prefix + kind + '/') && key.split('/').length === 4)
          .map(({ key, value }) => {
            if (!validCloudRecord(key, cloudBody(key, value))) throw new Error('Invalid child record');
            return value as T;
          }) : [];
      snapshot = {
        workspace: workspace ?? null, jobs: list<JobDoc>('jobs'),
        things: list<Thing>('things').sort(compareThings),
        bills: list<Bill>('bills').sort((a, b) => b.period_end.localeCompare(a.period_end) || b.id.localeCompare(a.id)),
        readings: list<MeterReading>('readings').sort((a, b) => b.at.localeCompare(a.at)),
        cards: list<RateCard>('cards'),
      };
    } catch (error) {
      throw new LoadError(error);
    }
    publishedLoad = loadNumber;
    for (const fn of subscribers) fn(snapshot);
  }

  const root = async (tx: Tx) => (await tx.keys('records')).find(isWorkspace);
  async function write<T>(fn: (tx: Tx) => Promise<T>) {
    const result = await store.tx([...writeTables, 'private'], fn);
    await load();
    onWrite?.();
    return result;
  }

  async function appWorkspace(tx: Tx) {
    const path = await root(tx);
    if (!path) throw new Error('No workspace');
    return path;
  }

  async function putDomainRecord(tx: Tx, workspace: string | undefined, path: string, record: DomainRecord | null) {
    if (!workspace || !path.startsWith(workspace + '/') || !syncPath(path)?.domain) {
      throw new Error('Invalid app record path');
    }
    await recordChange(store, tx, path, record);
  }

  async function putWattsRecord(tx: Tx, workspace: string, kind: string, record: DomainRecord & { id: string }) {
    const path = workspace + '/' + kind + '/' + record.id;
    if (canonical(await tx.get('records', path)) !== canonical(record)) {
      await putDomainRecord(tx, workspace, path, record);
    }
  }

  async function recordsIn<T>(tx: Tx, workspace: string, kind: string): Promise<T[]> {
    const keys = (await tx.keys('records')).filter(key => key.startsWith(workspace + '/' + kind + '/'));
    const rows = await Promise.all(keys.map(key => tx.get<T>('records', key)));
    return rows.filter(row => row !== undefined);
  }

  async function savePull(
    workspace: Workspace, rows: DomainRow[], stillCurrent: () => boolean, baseline?: Map<string, string>, seq?: number,
  ) {
    const path = workspacePath(workspace.id);
    if (!validCloudRecord(path, workspace)) throw new Error('Invalid workspace record');
    const isChild = (key: string) => key.startsWith(path + '/') && !!syncPath(key)?.domain;
    for (const row of rows) {
      if (!isChild(row.path) || !validCloudRecord(row.path, row.value)) throw new Error('Invalid remote child');
    }
    await store.tx(['records', 'changes', 'meta'], async (tx) => {
      const current = await root(tx);
      if (!stillCurrent() || (current && current !== path) || (!current && baseline)) return;
      if (baseline && (await tx.get<number>('meta', 'seq')) !== seq) return;
      const waiting = new Set<string>();
      for (const key of await tx.keys('changes')) {
        const change = await tx.get<Change>('changes', key);
        if (change) waiting.add(change.path);
      }
      const existing = new Map<string, DomainRecord>();
      for (const key of await tx.keys('records')) {
        if (isChild(key)) existing.set(key, (await tx.get<DomainRecord>('records', key))!);
      }
      const unchanged = (key: string) => !waiting.has(key) &&
        (!baseline || baseline.get(key) === (existing.has(key) ? canonical(existing.get(key)) : undefined));
      const merged = new Map(existing);
      if (baseline) {
        const received = new Set(rows.map((row) => row.path));
        for (const key of baseline.keys()) {
          if (!received.has(key) && unchanged(key)) merged.delete(key);
        }
      }
      const updated = rows.filter(({ path }) => unchanged(path));
      for (const row of updated) merged.set(row.path, row.value);
      const filled = updated.map(({ path, value }) => ({ path, value: pulledRecord(path, value, existing.get(path), merged) }));
      if (!stillCurrent()) return;
      if (!current) tx.put('records', path, workspace);
      for (const key of existing.keys()) if (!merged.has(key)) tx.del('records', key);
      for (const row of filled) tx.put('records', row.path, row.value);
    });
    await load();
  }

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
        const children = (await tx.keys('records')).filter((key) => key.startsWith(path + '/') && syncPath(key));
        for (const key of children.sort((a, b) => b.split('/').length - a.split('/').length)) {
          await recordChange(store, tx, key, null);
          tx.del('meta', key);
        }
        for (const key of await tx.keys('private')) {
          if (key.startsWith(path + '/') || key.startsWith('cut-status/')) tx.del('private', key);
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
    putDomainRecord(path: string, record: DomainRecord | null) {
      return write(async tx => putDomainRecord(tx, await root(tx), path, record));
    },
    putThing(thing: Thing, limit = 60) {
      return write(async tx => {
        const path = await appWorkspace(tx);
        const prefix = path + '/things/';
        const keys = await tx.keys('records');
        if (!keys.includes(prefix + thing.id) && keys.filter(key => key.startsWith(prefix)).length >= limit) return false;
        await putWattsRecord(tx, path, 'things', thing);
        return true;
      });
    },
    updateUsage(field: 'hours_per_day' | 'duty_percent', values: Record<string, number>) {
      return write(async tx => {
        const path = await appWorkspace(tx);
        for (const [id, value] of Object.entries(values)) {
          const previous = await tx.get<Thing>('records', path + '/things/' + id);
          if (previous && previous[field] !== value) await putWattsRecord(tx, path, 'things', { ...previous, [field]: value });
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
        const things = (await recordsIn<Thing>(tx, path, 'things')).sort(compareThings);
        const safe = billSyncRecord(bill.id, { ...bill, quotes: {} }, splitBill(things, bill));
        const details = localPrivateFields(bill);
        if (Object.keys(details).length) tx.put('private', path + '/bills/' + bill.id, details);
        await putWattsRecord(tx, path, 'bills', safe);
      });
    },
    billDetails(id: string) {
      const ws = snapshot.workspace;
      return ws ? store.get<BillDetails>('private', workspacePath(ws.id) + '/bills/' + id) : Promise.resolve(undefined);
    },
    putReading(reading: MeterReading) {
      return write(async tx => {
        const path = await appWorkspace(tx);
        const previous = await recordsIn<MeterReading>(tx, path, 'readings');
        const last = previous.sort((a, b) => b.at.localeCompare(a.at))[0] ?? null;
        const result = meterUse(reading, last);
        if (result.ok) await putWattsRecord(tx, path, 'readings', reading);
        return result;
      });
    },
    putCards(cards: RateCard[], workspaceId: string) {
      return write(async (tx) => {
        const path = await root(tx);
        if (path !== workspacePath(workspaceId)) return;
        for (const card of cards) await putWattsRecord(tx, path, 'cards', card);
      });
    },
    async seedWattsDemo() {
      if (!(import.meta.env.DEV || import.meta.env.MODE === 'e2e')) return;
      const { default: fixture } = await import('@shared/fixtures/logic/domain_records.json');
      await store.tx(['records', 'private'], async tx => {
        const path = await root(tx);
        if (!path || (await tx.keys('records')).some(key => key.startsWith(path + '/') && syncPath(key)?.domain)) return;
        for (const [kind, schema] of Object.entries({ things: 'thing', bills: 'bill', readings: 'reading', cards: 'card' })) {
          const sample = fixture.cases.find(row => row.schema === schema + '.schema.json')?.record;
          if (!sample || !('id' in sample)) throw new Error('Invalid demo data');
          const child = path + '/' + kind + '/' + sample.id;
          const record = cloudBody(child, sample)!;
          if (kind === 'bills') {
            record.reading_kind = 'estimated';
            tx.put('private', child, {
              customer_name: 'SAMPLE CUSTOMER', account_number: 'DUMMY ACCOUNT', service_address: 'SAMPLE ADDRESS',
            });
          }
          if (!validCloudRecord(child, record)) throw new Error('Invalid demo data');
          tx.put('records', child, record);
        }
      });
      await load();
    },
    pullTree(tree: Tree, stillCurrent: () => boolean = () => true) {
      return savePull(tree.workspace, tree.children ?? [], stillCurrent);
    },
    async pullWorkspace(remote: TreeRemote, uid: string) {
      const tree = await remote.tree(uid);
      if (tree) await savePull(tree.workspace, tree.children ?? [], () => true);
    },
    pullChildren(remote: TreeRemote, stillCurrent: () => boolean = () => true) {
      // Firestore can share a response between overlapping reads of one collection. Finish the older
      // pull before taking a new baseline, so a pre-save response cannot remove an upload we just acknowledged.
      const pull = childPull.catch(() => undefined).then(async () => {
        const workspace = snapshot.workspace;
        if (!workspace || !remote.children || !childCollections().length || !stillCurrent()) return;
        const prefix = workspacePath(workspace.id) + '/';
        const baseline = await store.tx(['records', 'changes', 'meta'], async (tx) => {
          const rows = new Map<string, string>();
          for (const path of await tx.keys('records')) {
            if (path.startsWith(prefix) && syncPath(path)?.domain) rows.set(path, canonical(await tx.get('records', path)));
          }
          const pending = new Set<string>();
          for (const key of await tx.keys('changes')) {
            const change = await tx.get<Change>('changes', key);
            if (change) pending.add(change.path);
          }
          return { rows, pending, seq: await tx.get<number>('meta', 'seq') };
        });
        const rows = await remote.children(workspace.id);
        if (rows.length === 0 && remote.isFreshEmptyMemoryRemote?.()) return;
        // If anything was journaled during the read, retry on the next sync instead of applying an old snapshot.
        await savePull(workspace, rows.filter(({ path }) => !baseline.pending.has(path)), stillCurrent,
          new Map([...baseline.rows].filter(([path]) => !baseline.pending.has(path))), baseline.seq);
      });
      childPull = pull;
      return pull;
    },
  };
}

export type Repo = ReturnType<typeof createRepo>;
