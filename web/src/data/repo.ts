import { recordChange, writeTables } from './journal';
import type { OwnerStore, Tx } from './ownerStore';
import { isWorkspaceRecord } from './schemas';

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
  let snapshot: Snapshot = { workspace: null, jobs: [] };
  const subscribers = new Set<(value: Snapshot) => void>();

  async function load() {
    try {
      const records = await store.all<Workspace | JobDoc>('records');
      const workspace = records.find(({ key }) => isWorkspace(key))?.value as Workspace | undefined;
      if (workspace !== undefined && !isWorkspaceRecord(workspace)) throw new Error('Invalid workspace record');
      const prefix = workspace ? workspacePath(workspace.id) + '/jobs/' : '';
      const jobs = workspace ? records.filter(({ key }) => key.startsWith(prefix)).map(({ value }) => value as JobDoc) : [];
      snapshot = { workspace: workspace ?? null, jobs };
    } catch (error) {
      throw new LoadError(error);
    }
    for (const fn of subscribers) fn(snapshot);
  }

  const root = async (tx: Tx) => (await tx.keys('records')).find(isWorkspace);
  async function write<T>(fn: (tx: Tx) => Promise<T>) {
    const result = await store.tx([...writeTables], fn);
    await load();
    onWrite?.();
    return result;
  }

  return {
    load,
    snap: () => snapshot,
    subscribe(fn: (value: Snapshot) => void) {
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
        for (const key of await tx.keys('records')) if (key.startsWith(path + '/jobs/')) await recordChange(store, tx, key, null);
        await recordChange(store, tx, path, null);
      });
    },
    putJob(job: JobDoc) {
      return write(async (tx) => {
        const path = await root(tx);
        if (path) await recordChange(store, tx, path + '/jobs/' + job.id, job);
      });
    },
  };
}

export type Repo = ReturnType<typeof createRepo>;
