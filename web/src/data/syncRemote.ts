// The cloud side of journal replay: Firestore transactions under users/<uid>/, and an in memory twin for tests.
import { doc, collection, getDocs, runTransaction, getDoc, query, limit, orderBy, type Firestore } from 'firebase/firestore';
import type { Workspace } from './repo';
import { recordHash, type SyncRemote } from './journal';
import { isWorkspaceRecord } from './schemas';

export type Tree = { workspace: Workspace };
export type TreeRemote = SyncRemote & { tree(ownerUid: string): Promise<Tree | null> };

export async function readWorkspace(db: Firestore, uid: string): Promise<Tree | null> {
  const roots = await getDocs(query(collection(db, 'users', uid, 'workspaces'), orderBy('updated_at', 'desc'), limit(1)));
  if (roots.empty) return null;
  const workspace = roots.docs[0]!.data();
  if (!isWorkspaceRecord(workspace)) throw new Error('Invalid workspace record');
  return { workspace: workspace as Workspace };
}

export function createFirestoreRemote(db: Firestore, uid: () => string | null): TreeRemote {
  const ref = (p: string) => {
    const u = uid();
    if (!u) throw new Error('no sign in');
    return doc(db, `users/${u}/${p}`);
  };
  return {
    async apply(p, base, after, afterHash) {
      try {
        return await runTransaction(db, async (tx) => {
          const r = ref(p);
          const snap = await tx.get(r);
          const cloudHash = await recordHash(snap.exists() ? snap.data() : null);
          if (cloudHash === afterHash) return 'same' as const;
          if (cloudHash !== base) return 'conflict' as const;
          if (after) tx.set(r, after); else tx.delete(r);
          return 'ok' as const;
        });
      } catch (e) {
        const code = (e as { code?: string }).code ?? '';
        if (code === 'permission-denied') return 'denied';
        throw e;
      }
    },
    async read(p) {
      const s = await getDoc(ref(p));
      return s.exists() ? (s.data() as Record<string, unknown>) : null;
    },
    tree: (ownerUid) => readWorkspace(db, ownerUid),
  };
}

/** In memory cloud for tests. `crashAfterCommit` makes the next apply commit and then throw, like a killed app. */
export function createMemoryRemote() {
  const docs = new Map<string, Record<string, unknown>>();
  let online = true;
  let crashNext = false;
  let validate: (p: string, d: Record<string, unknown> | null) => boolean = () => true;
  const remote: TreeRemote & {
    docs: Map<string, Record<string, unknown>>;
    setOnline(v: boolean): void;
    crashAfterCommit(): void;
    setValidator(f: typeof validate): void;
  } = {
    docs,
    setOnline(v) { online = v; },
    crashAfterCommit() { crashNext = true; },
    setValidator(f) { validate = f; },
    async apply(p, base, after, afterHash) {
      if (!online) throw new Error('unavailable');
      const cur = docs.get(p) ?? null;
      const h = await recordHash(cur);
      if (h === afterHash) return 'same';
      if (h !== base) return 'conflict';
      // Revisions advance one step per write, as in Firestore rules.
      if (cur && after && 'revision' in cur && !(after.id === cur.id && after.created_at === cur.created_at && after.revision === Number(cur.revision) + 1)) return 'denied';
      if (!validate(p, after)) return 'denied';
      if (after) docs.set(p, structuredClone(after)); else docs.delete(p);
      if (crashNext) { crashNext = false; throw new Error('killed after commit'); }
      return 'ok';
    },
    async read(p) {
      if (!online) throw new Error('unavailable');
      return docs.get(p) ?? null;
    },
    async tree() {
      if (!online) throw new Error('unavailable');
      const root = [...docs.entries()].find(([path]) => /^workspaces\/[^/]+$/.test(path));
      return root ? { workspace: structuredClone(root[1]) as Workspace } : null;
    },
  };
  return remote;
}
