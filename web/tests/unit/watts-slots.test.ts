import { expect, it } from 'vitest';
import { cutLines, noteView } from '../../src/logic/wording';
import records from '@shared/fixtures/logic/domain_records.json';
import type { BillUse, ThingUse } from '@shared/logic/watts';

const bill = records.cases[2]!.record as BillUse;
const label = records.cases[1]!.record as ThingUse & { name: string };
const things = [label, { ...label, name: 'Fridge' }, { ...label, name: 'Fan' }];

it('shows built-in lines when the cut text contains a digit', () => {
  const cuts = cutLines(things, bill, 'USD', [{ thing_name: 'A/C', text: 'Save 999' }]);
  expect(cuts.length).toBeGreaterThanOrEqual(3);
  expect(cuts.length).toBeLessThanOrEqual(5);
  expect(cuts.find(cut => cut.thing_name === 'A/C')?.text).toContain('Run it 7 hours a day');
  expect(JSON.stringify(cuts)).not.toContain('999');
});

it('falls back for a model digit and blocks both exports until every slot is filled', () => {
  const raw = { subject: 'Call 123', body: 'Estimated bill' };
  expect(noteView('estimated', raw, { NAME: 'Adrian' }))
    .toMatchObject({ subject: 'Please check my power bill', canCopy: false, canShare: false });
  expect(noteView('estimated', raw, {
    NAME: 'Adrian', ACCOUNT: 'Example', READINGS_TABLE: 'Oct 31 · 1000', BILL_DATE: 'Oct 31, 2026',
  })).toMatchObject({ subject: 'Please check my power bill', canCopy: true, canShare: true });
});
