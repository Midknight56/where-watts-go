import { afterEach, expect, it } from 'vitest';
import records from '@shared/fixtures/logic/domain_records.json';
import { boot, openGate, stop } from './app/boot';

// A bill's customer name, account number and service address are device only (shared/tables/device_only.json) and
// are kept in the private table, apart from the synced bill. A cloud send whose words hold one of them must be held,
// even when no pattern matches it.
let core: Awaited<ReturnType<typeof boot>>;
afterEach(() => stop(core));

const send = (prompt: string) =>
  core.app.hybrid.router.run('model_test', { prompt }, { mode: 'ONLY_IN_CLOUD', consentGiven: true });

it('holds a cloud send that holds a saved customer name, account or address, and sends other words', async () => {
  core = await boot('', { seedWorkspace: true });
  const bill = records.cases[2]!.record as Record<string, unknown>;
  await core.app.repo.putBill({
    ...bill, id: crypto.randomUUID(),
    customer_name: 'Jordan Quill', account_number: 'Acct Nine Nine', service_address: 'Pine Row flat',
  } as never);
  await openGate(core);
  await expect(send('The fridge uses about 40 kWh a month.')).resolves.toMatchObject({ source: 'cloud' });
  const sent = core.app.demo!.calls.length;
  for (const prompt of ['Jordan Quill pays this bill.', 'Account Acct Nine Nine is due.', 'It is at Pine Row flat.']) {
    await expect(send(prompt)).rejects.toMatchObject({ kind: 'forbidden_mode' });
  }
  expect(core.app.demo!.calls).toHaveLength(sent);
});
