import { checkEstimatedBill, meterUse, type Reading } from '@shared/logic/watts';
import { t } from '../app/strings';

export function meterEntry(reading: Reading, last: Reading | null) {
  const result = meterUse(reading, last);
  const message = result.ok
    ? result.flag ? t('check_reading') : last ? null : t('meter_first')
    : t(result.reason === 'lower' ? 'meter_lower' : 'required_fields');
  return { ...result, message };
}

export function billCheckView(bill: Parameters<typeof checkEstimatedBill>[0], readings: Reading[]) {
  const reading = readings.find(row => row.at.slice(0, 10) === bill.period_end) ?? null;
  return {
    ...checkEstimatedBill(bill, reading), reading,
    message: t(({ read: 'bill_read', estimated: 'bill_estimated', unknown: 'bill_unknown' })[bill.reading_kind]),
  };
}
