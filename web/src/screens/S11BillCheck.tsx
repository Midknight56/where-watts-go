import { useEffect } from 'preact/hooks';
import { formatBillPeriod, formatReadingsTable } from '@shared/logic/display';
import { app } from '../app/core';
import { go, useWatts } from '../app/route';
import { billCheckView } from '../logic/meter';
import { Button, t } from '../ui/parts';

export function BillCheckScreen({ id }: { id?: string }) {
  const { snap } = useWatts();
  const bill = id ? snap.bills.find(row => row.id === id) : snap.bills[0];
  const result = bill && billCheckView(bill, snap.readings);
  const outcome = result?.differs ? 'readings_differ' : bill?.reading_kind;
  useEffect(() => { if (outcome) app.telemetry.log('bill_check', { outcome }); }, [bill?.id, outcome]);
  return (
    <section data-screen="S11" class="stack">
      <Button small class="backbtn" onClick={() => go('bills')}>{t('common.back')}</Button>
      <h1 class="title">{t('bill_check_title')}</h1>
      {!bill || !result ? <p>{t('no_bills')}</p> : <>
        <p>{formatBillPeriod(bill)}</p>
        <p>{result.message}</p>
        {result.differs && <p>{t('bill_readings_differ')}</p>}
        <dl class="stack card">
          <dt>{t('from_bill')}</dt>
          {bill.prev_reading !== null && <dd>{formatReadingsTable([{ at: bill.period_start, value: bill.prev_reading }], bill.period_end)}</dd>}
          {bill.curr_reading !== null && <dd>{formatReadingsTable([{ at: bill.period_end, value: bill.curr_reading }])}</dd>}
          <dt>{t('from_meter')}</dt>
          {snap.readings.length > 0 && <dd class="pre-line">{formatReadingsTable(snap.readings, bill.period_end)}</dd>}
        </dl>
        {result.estimated && <Button onClick={() => go('note/' + bill.id)}>{t('open_note')}</Button>}
      </>}
    </section>
  );
}
