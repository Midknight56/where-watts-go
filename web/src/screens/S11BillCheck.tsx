import { useEffect } from 'preact/hooks';
import { formatBillPeriod, formatReadingsTable } from '@shared/logic/display';
import { app } from '../app/core';
import { go, useWatts } from '../app/route';
import { billCheckView } from '../logic/meter';
import { BottomAction, Button, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';

export function BillCheckScreen({ id }: { id?: string }) {
  const { snap } = useWatts();
  const bill = id ? snap.bills.find(row => row.id === id) : snap.bills[0];
  const result = bill && billCheckView(bill, snap.readings);
  const outcome = result?.differs ? 'readings_differ' : bill?.reading_kind;
  useEffect(() => { if (outcome) app.telemetry.log('bill_check', { outcome }); }, [bill?.id, outcome]);
  return (
    <section data-screen="S11" class="stack">
      <ScreenHead title={t('bill_check_title')} back={() => go('bills')} />
      {!bill || !result ? <p>{t('no_bills')}</p> : <>
        <p class="flush period">{formatBillPeriod(bill)}</p>
        <p class={result.estimated || result.differs ? 'notice' : 'notice plain'}><Icon name="info" />{result.message}</p>
        {result.differs && <p>{t('bill_readings_differ')}</p>}
        <dl class="reading-cards">
          <div class="reading-card">
            <dt class="reading-head"><Icon name="receipt_long" />{t('from_bill')}</dt>
            {bill.prev_reading !== null && <dd class="reading-row">{formatReadingsTable([{ at: bill.period_start, value: bill.prev_reading }], bill.period_end)}</dd>}
            {bill.curr_reading !== null && <dd class="reading-row">{formatReadingsTable([{ at: bill.period_end, value: bill.curr_reading }])}</dd>}
          </div>
          <div class="reading-card meter">
            <dt class="reading-head"><Icon name="electric_meter" />{t('from_meter')}</dt>
            {snap.readings.length > 0 && <dd class="reading-row pre-line">{formatReadingsTable(snap.readings, bill.period_end)}</dd>}
          </div>
        </dl>
        {result.estimated && <BottomAction><Button kind="main" onClick={() => go('note/' + bill.id)}><Icon name="sticky_note_2" />{t('open_note')}</Button></BottomAction>}
      </>}
    </section>
  );
}
