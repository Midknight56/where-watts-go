import { formatBillShare, sliceLine, splitBill, splitLine, type BillUse, type ThingUse } from '@shared/logic/watts';
import { t } from '../app/strings';

export const energyNumber = (value: number) => new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 }).format(value);

export function billView(things: (ThingUse & { name: string })[], bill: BillUse | null, currency: string) {
  const split = splitBill(things, bill);
  const largest = split.slices.reduce<(typeof split.slices)[number] | undefined>(
    (best, slice) => !best || slice.kwh > best.kwh ? slice : best, undefined,
  );
  return {
    split,
    headline: largest?.cost && split.state !== 'over'
      ? t('thing_bill_share', { thing: largest.name, share: formatBillShare(largest.cost, currency) }) : null,
    line: splitLine(split, currency) ?? (split.billed_kwh === null ? null : t('split_explains', {
      explained: energyNumber(split.explained_kwh), billed: energyNumber(split.billed_kwh),
    })),
    rows: split.slices.map(slice => bill ? sliceLine(split, slice, currency) : t('day_kwh', { kwh: energyNumber(slice.kwh) })),
  };
}

export function billAmount(bill: BillUse, currency: string) {
  return new Intl.NumberFormat('en-US', { style: 'currency', currency }).format(bill.total_amount / 100);
}
