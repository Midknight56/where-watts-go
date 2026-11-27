import { expect, it } from 'vitest';
import { cutLines, noteView } from '../../src/logic/wording';
import records from '@shared/fixtures/logic/domain_records.json';
import type { BillUse, ThingUse } from '@shared/logic/watts';

const bill = records.cases[2]!.record as BillUse;
const label = records.cases[1]!.record as ThingUse & { name: string };
const things = [label, { ...label, name: 'Fridge' }, { ...label, name: 'Fan' }];

it('builds cut lines from the app savings', () => {
  const cuts = cutLines(things, bill, 'USD');
  expect(cuts.length).toBeGreaterThanOrEqual(3);
  expect(cuts.length).toBeLessThanOrEqual(5);
  expect(cuts.find(cut => cut.thing_name === 'A/C')?.text).toContain('Run it 7 hours a day');
  expect(cuts.every(cut => /kWh and \$\d+ a month\.$/.test(cut.text))).toBe(true);
});

it('leaves out a thing that already runs all day, so no line asks to run a fridge 23 hours', () => {
  const cuts = cutLines([label, { ...label, name: 'Fridge', hours_per_day: 24 }, { ...label, name: 'Fan' }], bill, 'USD');
  expect(cuts.map(cut => cut.thing_name)).not.toContain('Fridge');
  expect(cuts.map(cut => cut.thing_name)).toContain('Fan');
});

it('falls back for a model digit and blocks both exports until every slot is filled', () => {
  const raw = 'Could you please check the estimated reading on bill 123?';
  expect(noteView('estimated', raw, { NAME: 'Adrian' }))
    .toMatchObject({ subject: 'Please check my power bill', canCopy: false, canShare: false });
  expect(noteView('estimated', raw, {
    NAME: 'Adrian', ACCOUNT: 'Example', READINGS_TABLE: 'Oct 31 · 1000', BILL_DATE: 'Oct 31, 2026',
  })).toMatchObject({ subject: 'Please check my power bill', canCopy: true, canShare: true, usedDraft: false });
});

it('puts only the checked request into the app note', () => {
  const request = 'Could you please check why my meter readings do not match the bill?';
  const values = { NAME: 'Alex', ACCOUNT: 'A-74', READINGS_TABLE: 'Oct 31 · 1000', BILL_DATE: 'Oct 31, 2026' };
  expect(noteView('readings_differ', request, values)).toMatchObject({
    subject: 'Please check my power bill', canCopy: true, canShare: true, usedDraft: true,
    body: `Hello,\n\n${request}\n\nMy account is A-74. My bill is dated Oct 31, 2026. Here are my meter readings:\n\nOct 31 · 1000\n\nThank you,\nAlex`,
  });
  expect(noteView('readings_differ', request, { NAME: 'Alex' })).toMatchObject({
    body: '', canCopy: false, canShare: false, usedDraft: false,
  });
});
