import { periodDays, splitBill } from '@shared/logic/watts';
import type { Bill, Thing } from '../data/repo';
import type { DomainRecord } from '../data/schemas';

export function fillDerived(path: string, record: DomainRecord, rows: ReadonlyMap<string, DomainRecord>): DomainRecord {
  const [, workspaceId, kind] = path.split('/');
  if (kind !== 'bills') return record;
  const bill = record as Bill;
  if (periodDays(bill.period_start, bill.period_end) === null) return record;
  const prefix = `workspaces/${workspaceId}/things/`;
  const things = [...rows].filter(([key]) => key.startsWith(prefix) && key.split('/').length === 4)
    .map(([, row]) => row as Thing).sort((a, b) => a.at.localeCompare(b.at) || a.id.localeCompare(b.id));
  return { ...record, split: splitBill(things, bill) };
}
