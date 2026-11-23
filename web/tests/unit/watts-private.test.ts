import { expect, it } from 'vitest';
import { createMemoryStore, createManualSignal, type AiBackend, type CallInput } from '@kit';
import { createHybrid } from '../../src/ai/hybrid';
import { createMemoryOwnerStore } from '../../src/data/ownerStore';
import { createRepo } from '../../src/data/repo';
import { changes } from '../../src/data/journal';
import { readLabelPhoto, readMeterPhoto, writeProviderNote } from '../../src/logic/requests';
import records from '@shared/fixtures/logic/domain_records.json';
import type { BillUse, ReadingKind } from '@shared/logic/watts';

const bill = records.cases[2]!.record as BillUse & {
  id: string; reading_kind: ReadingKind; fixed_charges: number | null;
  prev_reading: number | null; curr_reading: number | null; split: null;
};

const privateBill = {
  account_number: 'DUMMY ACCOUNT', customer_name: 'SAMPLE CUSTOMER', service_address: 'SAMPLE ADDRESS',
};
const image = { mimeType: 'image/png', base64: 'ZmFrZSBwaWN0dXJl', bytes: 12 };

it('keeps bill details out of the journal and every cloud request and asks before each photo', async () => {
  const store = createMemoryOwnerStore('local/watts-private');
  const repo = createRepo({ store });
  await repo.createWorkspace({ name: 'Home', currency: 'USD' });
  await repo.putBill({ ...bill, id: crypto.randomUUID(), ...privateBill, quotes: { kwh_billed: 'SAMPLE CUSTOMER used 400 kWh' } });

  const bodies: CallInput[] = [];
  const backend: AiBackend = {
    initializeDeviceModel: async () => {},
    model: () => ({
      async generate(input) {
        bodies.push(structuredClone(input));
        const output = input.prompt.includes('estimated')
          ? { subject: 'Please check this bill', body: '{{NAME}} {{ACCOUNT}} {{READINGS_TABLE}} {{BILL_DATE}}' }
          : input.prompt.toLowerCase().includes('meter') ? { digits: '1234' } : { text: '120 W' };
        return { text: JSON.stringify(output), source: 'cloud', sourceReported: true };
      },
      async stream() { throw new Error('Unexpected streaming call'); },
    }),
  };
  let allow = false;
  let asks = 0;
  const hybrid = createHybrid({
    backend, source: {
      async fetchAndActivate() { return true; },
      getString: key => key === 'cloud_enabled' ? 'true' : undefined,
      hasFetched: () => true,
    }, kv: createMemoryStore(), owner: () => store, signal: createManualSignal(true), deviceId: crypto.randomUUID(),
    ask: async () => { asks++; return allow ? 'send' : 'not_now'; },
    isCloudOn: () => true, hasStandingYes: () => false, handlers: {},
    languageModel: { availability: async () => 'unavailable' },
  });
  try {
    await hybrid.config.fetch();
    hybrid.config.setUserCloudSwitch(true);
    await readLabelPhoto(hybrid.router, image, true);
    await readMeterPhoto(hybrid.router, image, '2026-10-31', null);
    expect(bodies).toHaveLength(0);
    allow = true;
    await readLabelPhoto(hybrid.router, image, true);
    await readMeterPhoto(hybrid.router, image, '2026-10-31', null);
    await writeProviderNote(hybrid.router, 'estimated');
    expect(asks).toBe(5);
    expect(bodies.filter(body => body.attachments?.[0]?.base64 === image.base64)).toHaveLength(2);
    expect(bodies).toHaveLength(3);
    for (const payload of [JSON.stringify(await changes(store)), JSON.stringify(bodies)]) {
      for (const [key, value] of Object.entries(privateBill)) {
        expect(payload).not.toContain(key);
        expect(payload).not.toContain(value);
      }
    }
  } finally {
    hybrid.queue.stop();
  }
});
