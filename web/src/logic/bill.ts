import { checkBill, type BillAnswer } from '@shared/logic/billCheck';
import type { ReadingKind } from '@shared/logic/watts';
import { t } from '../app/strings';
import type { readBill } from './requests';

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

/**
 * What the bill screen shows after a read: the fields that passed (null when none did, so the form is left as it was),
 * their quotes, the side that answered and one line for the person.
 */
export function billRead(result: Awaited<ReturnType<typeof readBill>>) {
  const quotes: Partial<Record<keyof typeof emptyBill, string>> = {};
  const nothing = { values: null, quotes, side: null, message: t('no_model_bill') };
  if (!result) return nothing;
  const got = result.ok ? result.bill : result.partial;
  if (!Object.keys(got.quotes).length) {
    if (result.shapeOmissions.length) return { ...nothing, values: emptyBill, message: t('required_fields') };
    return result.ok || result.reason === 'fields' ? nothing : { ...nothing, message: billError(result.reason) };
  }
  const values = Object.fromEntries(Object.keys(emptyBill).map((key) => {
    const value = got[key as Field];
    const money = key === 'total_amount' || key === 'fixed_charges';
    return [key, value === null ? '' : money ? String(Number(value) / 100) : String(value)];
  })) as typeof emptyBill;
  const message = !result.ok ? billError(result.reason)
    : result.flag ? t(result.flag) : result.refused.length ? t('required_fields') : null;
  return { values, quotes: got.quotes as Partial<Record<keyof typeof emptyBill, string>>, side: result.side, message };
}

export function billError(reason: 'fields' | 'period' | 'reading_order') {
  return t({ fields: 'required_fields', period: 'bill_period_check', reading_order: 'bill_reading_order' }[reason]);
}
