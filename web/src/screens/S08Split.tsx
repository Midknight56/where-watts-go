import { energyPerDay } from '@shared/logic/watts';
import { useEffect } from 'preact/hooks';
import { app } from '../app/core';
import { go, useWatts } from '../app/route';
import { billView, energyNumber } from '../logic/watts';
import { Button, t } from '../ui/parts';
import type { Bill } from '../data/repo';

const fills = ['var(--main)', 'var(--device-text)', 'var(--focus)', 'var(--wait-text)'];

export function BillBreakdown({ bill, links = false }: { bill: Bill | null; links?: boolean }) {
  const { snap } = useWatts();
  const currency = String(snap.workspace?.currency ?? 'USD');
  const { split, headline, line, rows } = billView(snap.things, bill, currency);
  const extra = split.unexplained_kwh;
  const measured = snap.things.filter(thing => energyPerDay(thing).kwh !== null);
  const chartExtent = split.explained_kwh + (extra ?? 0);
  let x = 0;
  useEffect(() => { if (!links) app.telemetry.log('bill_split', { state: split.state }); }, [links, split.state]);
  return (
    <div class="stack">
      {!!(split.explained_kwh || extra) && (
        <svg class="waterline wide" aria-hidden="true" viewBox={['0', '0', chartExtent, '1'].join(' ')} preserveAspectRatio="none">
          {split.slices.map((slice, i) => {
            const start = x;
            x += slice.kwh;
            return <rect key={measured[i]?.id} x={start} width={slice.kwh} height={'1'} fill={fills[i % fills.length]} />;
          })}
          {!!extra && <rect x={x} width={extra} height={'1'} fill="var(--line)" />}
        </svg>
      )}
      <p class="small flush">{t(bill ? 'estimate_notice' : 'home_no_bill')}</p>
      {headline && <strong>{headline}</strong>}
      {line && <p class="flush">{line}</p>}
      {split.state === 'over' && <p class="small flush">{t('label_maximum')}</p>}
      {(rows.length > 0 || !!extra) && <table class="table">
        <thead><tr>
          <th scope="col">{t('thing_name')}</th>
          <th scope="col">{t('bill_energy')}</th>
        </tr></thead>
        <tbody>
          {split.slices.map((slice, i) => (
            <tr key={measured[i]?.id}>
              <th scope="row">
                {links ? <Button onClick={() => go('thing/' + measured[i]?.id)}>{slice.name}</Button> : slice.name}
              </th>
              <td>{rows[i]}</td>
            </tr>
          ))}
          {!!extra && <tr>
            <th scope="row">{t('unexplained')}</th>
            <td>{t('energy_kwh', { kwh: energyNumber(extra) })}</td>
          </tr>}
        </tbody>
      </table>}
    </div>
  );
}

export function Split({ id }: { id?: string }) {
  const { snap } = useWatts();
  const bill = id ? snap.bills.find(row => row.id === id) : snap.bills[0];
  return (
    <section data-screen="S8" class="stack">
      <Button small class="backbtn" onClick={() => go('home')}>{t('common.back')}</Button>
      <h1 class="title">{t('split_title')}</h1>
      <BillBreakdown bill={bill ?? null} />
      <div class="row-btns">
        <Button onClick={() => go('hours')}>{t('fix_hours')}</Button>
        <Button onClick={() => go('hours?mode=duty')}>{t('fix_percent')}</Button>
        {bill && <Button onClick={() => go('bill-check/' + bill.id)}>{t('bill_check_title')}</Button>}
      </div>
    </section>
  );
}
