import { checkBill, type BillAnswer } from '@shared/logic/billCheck';
import type { ReadingKind } from '@shared/logic/watts';
import { t } from '../app/strings';

type Field = keyof BillAnswer;
export const emptyBill = {
  period_start: '', period_end: '', kwh_billed: '', total_amount: '', fixed_charges: '',
  reading_kind: 'unknown' as ReadingKind, prev_reading: '', curr_reading: '',
};

export function typedBill(fields: Partial<typeof emptyBill>) {
  const quote = <T>(field: Field, value: T) => {
    const source = fields[field]?.trim();
    return source ? { value, quote: source } : null;
  };
  const number = (field: Field) => quote(field, Number(fields[field]));
  const normalized = checkBill(Object.values(fields).join('\n'), {
    period_start: quote('period_start', fields.period_start ?? ''),
    period_end: quote('period_end', fields.period_end ?? ''),
    kwh_billed: number('kwh_billed'), total_amount: number('total_amount'), fixed_charges: number('fixed_charges'),
    reading_kind: quote('reading_kind', fields.reading_kind ?? 'unknown'),
    prev_reading: number('prev_reading'), curr_reading: number('curr_reading'),
  });
  if (normalized.refused.length) return { ok: false, reason: 'fields' } as const;
  return normalized.ok ? { ...normalized, bill: { ...normalized.bill, quotes: {} } } : normalized;
}

export function billError(reason: 'fields' | 'period' | 'reading_order') {
  return t({ fields: 'required_fields', period: 'bill_period_check', reading_order: 'bill_reading_order' }[reason]);
}
