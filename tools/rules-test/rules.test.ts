import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc, type Firestore } from 'firebase/firestore';

const id = '00000000-0000-4000-8000-000000000001';
const path = `users/alice/workspaces/${id}`;
const date = '2026-11-17T12:00:00.000Z';
const shellWorkspace = { id, schema_version: 1, name: 'Example', revision: 1, created_at: date, updated_at: date };
const workspace = { ...shellWorkspace, currency: 'USD' };
const records = {
  things: {
    id, name: 'Kettle', watts: 1500, volts: null, amps: null, kwh_per_year: null,
    quotes: { watts: '1500 W' }, source: 'label', hours_per_day: 0.5, duty_percent: 100, side: 'device', at: date,
  },
  bills: {
    id, period_start: '2026-10-17', period_end: '2026-11-17', kwh_billed: 400, total_amount: 15000,
    fixed_charges: null, reading_kind: 'read', prev_reading: 100, curr_reading: 500, quotes: {},
    split: null,
  },
  readings: { id, at: '2026-11-17', value: 500, source: 'typed' },
  cards: { id, topic: 'energy_rate', quote: 'The rate is 37.5 cents per kWh.', source_name: 'Rate schedule' },
  jobs: {
    id, schema_version: 1, kind: 'rate_cards', state: 'queued', device_id: id, payload_ref: `work/${id}`,
    payload_bytes: 120, attempts: 0, model_index: 0, next_try_at: null, last_error: null,
    created_at: date, updated_at: date,
  },
};

const changes = {
  things: { hours_per_day: 1 },
  bills: { kwh_billed: 401 },
  readings: { value: 501 },
  cards: { topic: 'tax' },
  jobs: { state: 'running' },
};
const rulesFile = process.env.RULES_FILE ?? new URL('../../firebase/firestore.rules', import.meta.url);
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8081').split(':');
let env: RulesTestEnvironment;

const signedIn = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Firestore;
const signedOut = () => env.unauthenticatedContext().firestore() as unknown as Firestore;

async function seed(records: [string, Record<string, unknown>][]) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore() as unknown as Firestore;
    for (const [recordPath, data] of records) await setDoc(doc(db, recordPath), data);
  });
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-where-watts-go',
    firestore: { rules: readFileSync(rulesFile, 'utf8'), host, port: Number(port) },
  });
});
afterAll(async () => { await env?.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

describe('workspace access', () => {
  it('allows the owner to create and read a workspace with currency', async () => {
    const ref = doc(signedIn('alice'), path);
    await assertSucceeds(setDoc(ref, workspace));
    await assertSucceeds(getDoc(ref));
    await assertFails(getDoc(doc(signedOut(), path)));
  });

  it('denies a stranger reads, writes, and deletes', async () => {
    await setDoc(doc(signedIn('alice'), path), workspace);
    const ref = doc(signedIn('bob'), path);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, { ...workspace, revision: 2 }));
    await assertFails(deleteDoc(ref));
  });

  it('requires the exact fields, the document ID, and a name from 1 to 60 characters', async () => {
    const ref = doc(signedIn('alice'), path);
    await assertFails(setDoc(ref, { ...workspace, extra: true }));
    await assertFails(setDoc(ref, { ...workspace, id: '00000000-0000-4000-8000-000000000002' }));
    await assertFails(setDoc(ref, { ...workspace, name: '' }));
    await assertFails(setDoc(ref, { ...workspace, name: 'a'.repeat(61) }));
    await assertSucceeds(setDoc(ref, { ...workspace, name: 'a'.repeat(60) }));
  });

  it('requires a three-letter uppercase currency code', async () => {
    const ref = doc(signedIn('alice'), path);
    await assertFails(setDoc(ref, shellWorkspace));
    await assertFails(setDoc(ref, { ...workspace, currency: 'usd' }));
    await assertFails(setDoc(ref, { ...workspace, currency: 'US' }));
    await assertSucceeds(setDoc(ref, { ...workspace, currency: 'JMD' }));
  });

  it('requires the next revision and keeps the original creation time', async () => {
    const ref = doc(signedIn('alice'), path);
    await setDoc(ref, workspace);
    await assertFails(updateDoc(ref, { name: 'Stale', revision: 1 }));
    await assertFails(updateDoc(ref, { name: 'Skipped', revision: 3 }));
    await assertFails(updateDoc(ref, { created_at: '2026-11-18T12:00:00.000Z', revision: 2 }));
    await assertSucceeds(updateDoc(ref, { name: 'Renamed', revision: 2 }));
  });

  it('rejects signed out access and paths outside the shell records', async () => {
    const owner = signedIn('alice');
    await setDoc(doc(owner, path), workspace);
    const guest = env.unauthenticatedContext().firestore() as unknown as Firestore;
    await assertFails(getDoc(doc(guest, path)));
    await assertFails(setDoc(doc(owner, `${path}/extra/example`), { enabled: true }));
    await assertFails(getDoc(doc(owner, 'other/example')));
  });
});

describe('workspace subcollections', () => {
  for (const kind of Object.keys(records) as (keyof typeof records)[]) {
    const collectionPath = `${path}/${kind}`;
    const recordPath = `${collectionPath}/${id}`;
    const otherId = '00000000-0000-4000-8000-000000000002';
    const otherPath = `${collectionPath}/${otherId}`;
    const data = records[kind];

    it(`lets the owner create, read, list, update and delete ${kind}`, async () => {
      await seed([[path, workspace]]);
      const owner = signedIn('alice');
      const ref = doc(owner, recordPath);
      await assertSucceeds(setDoc(ref, data));
      await assertSucceeds(getDoc(ref));
      await assertSucceeds(getDocs(collection(owner, collectionPath)));
      await assertSucceeds(updateDoc(ref, changes[kind]));
      await assertSucceeds(deleteDoc(ref));
      await assertFails(setDoc(doc(owner, otherPath), data));
    });

    it.each([['stranger', () => signedIn('bob')], ['signed out user', signedOut]] as const)(
      `refuses a %s on ${kind}`,
      async (_, client) => {
        await seed([[path, workspace], [recordPath, data]]);
        const db = client();
        const ref = doc(db, recordPath);
        await assertFails(getDoc(ref));
        await assertFails(getDocs(collection(db, collectionPath)));
        await assertFails(setDoc(doc(db, otherPath), { ...data, id: otherId }));
        await assertFails(updateDoc(ref, changes[kind]));
        await assertFails(deleteDoc(ref));
      },
    );

    it(`blocks ${kind} creates and updates during deletion and allows cleanup`, async () => {
      await seed([[path, workspace], [recordPath, data]]);
      const owner = signedIn('alice');
      await assertSucceeds(setDoc(doc(owner, 'users/alice/deletion/marker'), {
        schema_version: 1, started_at: serverTimestamp(),
      }));
      await assertFails(setDoc(doc(owner, otherPath), { ...data, id: otherId }));
      const ref = doc(owner, recordPath);
      await assertFails(updateDoc(ref, changes[kind]));
      await assertSucceeds(deleteDoc(ref));
    });
  }

  it('refuses an unknown subcollection', async () => {
    await seed([[path, workspace]]);
    const owner = signedIn('alice');
    const ref = doc(owner, `${path}/extra/${id}`);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, { id }));
    await assertFails(deleteDoc(ref));
  });
});

describe('record validation', () => {
  it.each(['account_number', 'customer_name', 'service_address', 'bill_picture', 'bill_text', 'image', 'picture', 'photo_local_id'])(
    'refuses bill field %s at the top level and in quotes',
    async (field) => {
      await seed([[path, workspace]]);
      const ref = doc(signedIn('alice'), `${path}/bills/${id}`);
      const bill = records.bills;
      await assertFails(setDoc(ref, { ...bill, [field]: 'private' }));
      await assertFails(setDoc(ref, { ...bill, quotes: { [field]: 'private' } }));
    },
  );

  it.each(['things', 'readings'] as const)('refuses device-only pictures on %s', async (kind) => {
    await seed([[path, workspace]]);
    const ref = doc(signedIn('alice'), `${path}/${kind}/${id}`);
    await assertFails(setDoc(ref, { ...records[kind], photo_local_id: 'local-photo' }));
  });

  it.each([
    ['watts', 0], ['watts', 20001], ['hours_per_day', 25], ['duty_percent', 0], ['duty_percent', 101],
  ] as const)('refuses %s = %d', async (field, value) => {
    await seed([[path, workspace]]);
    await assertFails(setDoc(doc(signedIn('alice'), `${path}/things/${id}`), { ...records.things, [field]: value }));
  });

  it('refuses a negative meter reading', async () => {
    await seed([[path, workspace]]);
    await assertFails(setDoc(doc(signedIn('alice'), `${path}/readings/${id}`), { ...records.readings, value: -1 }));
  });

  it.each([
    ['things', 'source'], ['things', 'side'], ['bills', 'reading_kind'], ['readings', 'source'], ['cards', 'topic'],
  ] as const)('refuses an unknown %s %s', async (kind, field) => {
    await seed([[path, workspace]]);
    await assertFails(setDoc(doc(signedIn('alice'), `${path}/${kind}/${id}`), { ...records[kind], [field]: 'invalid' }));
  });

  it('keeps the split off the cloud: each device works it out again from the bill and the things', async () => {
    await seed([[path, workspace]]);
    const ref = doc(signedIn('alice'), `${path}/bills/${id}`);
    const bill = records.bills;
    const slice = { name: 'Kettle', kwh: 162, cost: { total_cents: 15000, kwh: 400, share_kwh: 162 } };
    const split = {
      state: 'under', explained_kwh: 162, billed_kwh: 400, unexplained_kwh: 238, message_key: null,
      slices: Array.from({ length: 6 }, (_, i) => ({ ...slice, name: `Thing ${i + 1}` })),
    };
    const quotes = {
      period_start: 'Oct 17', period_end: 'Nov 17', kwh_billed: '400 kWh', total_amount: '$150.00',
      fixed_charges: '$20.00', reading_kind: 'actual', prev_reading: '100 kWh', curr_reading: '500 kWh',
    };
    await assertFails(setDoc(ref, { ...bill, split }));
    await assertFails(setDoc(ref, { ...bill, split: { ...split, slices: [] } }));
    await assertSucceeds(setDoc(ref, { ...bill, fixed_charges: 2000, quotes }));
    await assertFails(updateDoc(ref, { split }));
    const { split: _split, ...noSplit } = bill;
    await assertFails(setDoc(doc(signedIn('alice'), `${path}/bills/${id}x`), { ...noSplit, id: `${id}x` }));
  });
});

describe('deletion marker', () => {
  it('uses server time, belongs to the owner, and blocks later writes', async () => {
    const owner = signedIn('alice');
    const ref = doc(owner, path);
    const markerPath = 'users/alice/deletion/marker';
    const marker = doc(owner, markerPath);
    const data = { schema_version: 1, started_at: serverTimestamp() };
    await setDoc(ref, workspace);
    await assertFails(setDoc(doc(signedIn('bob'), markerPath), data));
    await assertFails(setDoc(marker, { ...data, started_at: date }));
    await assertSucceeds(setDoc(marker, data));
    await assertSucceeds(getDoc(marker));
    await assertFails(getDoc(doc(signedIn('bob'), markerPath)));
    await assertFails(setDoc(marker, data));
    await assertFails(deleteDoc(marker));
    await assertFails(updateDoc(ref, { revision: 2 }));
    await assertSucceeds(deleteDoc(ref));
    await assertFails(setDoc(ref, workspace));
  });
});
