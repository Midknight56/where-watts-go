import { expect, it } from 'vitest';
import { meterEntry, billCheckView } from '../../src/logic/meter';
import records from '@shared/fixtures/logic/domain_records.json';
import type { BillUse, ReadingKind } from '@shared/logic/watts';

const bill = records.cases[2]!.record as BillUse & { reading_kind: ReadingKind; curr_reading: number | null };

it('refuses a reading lower than the previous reading', () => {
  expect(meterEntry({ at: '2026-10-31', value: 999 }, { at: '2026-10-30', value: 1000 }))
    .toMatchObject({ ok: false, message: 'This reading is lower than the last one.' });
});

it('shows that the bill says estimated, or that a same-day reading differs', () => {
  expect(billCheckView({ ...bill, reading_kind: 'estimated' }, [])).toMatchObject({ estimated: true, stated: true, differs: false });
  expect(billCheckView(bill, [{ at: '2026-10-31', value: 1021 }])).toMatchObject({ estimated: true, stated: false, differs: true });
  expect(billCheckView(bill, [{ at: '2026-10-31', value: 1020 }])).toMatchObject({ estimated: false, differs: false });
  expect(billCheckView(bill, [{ at: '2026-10-30', value: 1021 }])).toMatchObject({ estimated: false, differs: false });
});
