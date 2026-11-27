import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { builtinNote, type NoteCase } from '@shared/logic/slots';
import { createFakeBackend, type FakeStep } from '../../../kit/testing';
import { readLabel } from '../../../src/logic/label';
import { readBill, readHours, readLabelPhoto, readMeterPhoto, writeCuts, writeProviderNote } from '../../../src/logic/requests';
import { boot, stop } from './boot';

interface PhoneCase {
  id: string;
  input: { text?: string; line?: string; names?: string[]; kind?: NoteCase; at?: string };
  raw: string[];
  model_error?: string;
  expect: unknown;
}

const bank = import.meta.glob<PhoneCase[]>('../../../../shared/fixtures/phone-bank/*.json', {
  eager: true, import: 'default',
});
const device = { mode: 'ONLY_ON_DEVICE' } as const;
const photo = { base64: 'AA==', mimeType: 'image/png', bytes: 1 };

let core: Awaited<ReturnType<typeof boot>>;
beforeEach(async () => { core = await boot('&device=available&offline=1'); });
afterEach(async () => {
  vi.restoreAllMocks();
  await stop(core);
});

async function replay(read: string, row: PhoneCase) {
  const { router } = core.app.hybrid;
  const { text, line, names, at, kind } = row.input;
  switch (read) {
    case 'label': {
      const { facts, refused, flag } = await readLabel(router, text!, device);
      return { facts, refused, flag: !!flag };
    }
    case 'hours': {
      const { matched, pick, unread, refused } = await readHours(router, line!, names!, device);
      return { matched, pick, unread, refused };
    }
    case 'bill':
    case 'billphoto': {
      const result = await readBill(router, text ?? '', read === 'billphoto' ? photo : undefined);
      if (!result) return null;
      return result.ok ? { ok: true, bill: result.bill, refused: result.refused, flag: result.flag }
        : { ok: false, partial: result.partial, refused: result.refused, reason: result.reason };
    }
    case 'labelphoto': return readLabelPhoto(router, photo, false, { cloud: false });
    case 'meter': return readMeterPhoto(router, photo, at!, null, { cloud: false });
    case 'cuts': return (await writeCuts(router, names!, device))[0] ?? null;
    case 'note': return builtinNote(kind!, await writeProviderNote(router, kind!, device) ?? undefined);
    default: throw new Error(`Unknown phone read ${read}`);
  }
}

for (const [path, rows] of Object.entries(bank)) {
  const read = path.split('/').at(-1)!.replace(/\.json$/, '');
  for (const [index, row] of rows.entries()) {
    it(`${row.id} replay ${index + 1}`, async () => {
      const model = createFakeBackend();
      model.setDeviceState('available');
      const steps: FakeStep[] = row.raw.map(text => ({ text }));
      if (row.model_error) steps.push({ error: { message: row.model_error } });
      // A web retry can outlast the recording. The fake fails when its script runs out.
      model.answer('', steps);
      vi.spyOn(core.app.demo!, 'model').mockImplementation(model.model);

      expect(await replay(read, row)).toEqual(row.expect);
      expect(model.calls.filter(call => call.source === 'device')).toHaveLength(row.raw.length);
      expect(model.calls.length).toBeGreaterThan(0);
      expect(model.calls.every(call => call.mode === 'ONLY_ON_DEVICE')).toBe(true);
    });
  }
}
