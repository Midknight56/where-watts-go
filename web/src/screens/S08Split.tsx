import { energyPerDay } from '@shared/logic/watts';
import { useEffect } from 'preact/hooks';
import { app } from '../app/core';
import { go, useWatts } from '../app/route';
import { billView, energyNumber } from '../logic/watts';
import { Button, t } from '../ui/parts';
import { Icon, ListRow, ScreenHead } from '../ui/frame';
import type { Bill } from '../data/repo';

const fills = ['var(--accent)', 'var(--saving)', 'var(--focus)', 'var(--wait-text)'];

/** The first money amount in a sentence, so it can be shown in copper words (the words stay the same). */
export function Statement({ text }: { text: string }) {
  const m = /(\p{Sc}\s?\d[\d.,]*|\d[\d.,]*\s?\p{Sc})/u.exec(text);
  if (!m) return <p class="statement">{text}</p>;
  return <p class="statement">{text.slice(0, m.index)}<span class="money">{m[0]}</span>{text.slice(m.index + m[0].length)}</p>;
}

/** A thing on the wire: its name is the button's name and its energy and cost describe it (as the table row did). */
function ThingRow({ id, name, sub, onClick }: { id: string; name: string; sub?: string; onClick?: () => void }) {
  const inner = (
    <>
      <span class="row-body"><span class="row-text">
        <span class="row-name">{name}</span>
        {sub && <span class="row-sub" id={id}>{sub}</span>}
      </span></span>
      {onClick && <Icon name="chevron_right" class="row-chevron" />}
    </>
  );
  return (
    <div role="listitem" class="list-item">
      {onClick ? <button class="list-row" onClick={onClick} aria-label={name} aria-describedby={sub ? id : undefined} data-row="thing">{inner}</button>
        : <div class="list-row" data-row="thing">{inner}</div>}
    </div>
  );
}

export function BillBreakdown({ bill, links = false }: { bill: Bill | null; links?: boolean }) {
  const { snap } = useWatts();
  const currency = String(snap.workspace?.currency ?? 'USD');
  const { split, headline, line, rows } = billView(snap.things, bill, currency);
  const extra = split.unexplained_kwh;
  const measured = snap.things.filter(thing => energyPerDay(thing).kwh !== null);
  const chartExtent = split.explained_kwh + (extra ?? 0);
  useEffect(() => { if (!links) app.telemetry.log('bill_split', { state: split.state }); }, [links, split.state]);
  const hasRows = split.slices.length > 0 || !!extra;
  return (
    <div class="stack">
      {headline && <Statement text={headline} />}
      {(line || hasRows) && (
        <div class="meter-card" data-meter-card>
          {line && <p class="meter-line"><Icon name="electric_meter" />{line}</p>}
          {!!chartExtent && (
            <div class="meter-bar" aria-hidden="true">
              {split.slices.map((slice, i) => (
                <span key={measured[i]?.id} style={{ '--share': slice.kwh, '--fill': fills[i % fills.length] }} />
              ))}
              {!!extra && <span class="rest" style={{ '--share': extra }} />}
            </div>
          )}
          {hasRows && (
            <div class="wire-list" role="list" aria-label={t('bill_energy')}>
              {split.slices.map((slice, i) => (
                <ThingRow key={measured[i]?.id} id={`row-${i}`} name={slice.name} sub={rows[i]}
                  onClick={links && measured[i] ? () => go('thing/' + measured[i]!.id) : undefined} />
              ))}
              {!!extra && <div class="unexplained-wrap" role="none"><ListRow name={t('unexplained')} value={t('energy_kwh', { kwh: energyNumber(extra) })} data="unexplained" /></div>}
            </div>
          )}
        </div>
      )}
      <p class="small flush">{t(bill ? 'estimate_notice' : 'home_no_bill')}</p>
      {split.state === 'over' && <p class="small flush">{t('label_maximum')}</p>}
    </div>
  );
}

export function Split({ id }: { id?: string }) {
  const { snap } = useWatts();
  const bill = id ? snap.bills.find(row => row.id === id) : snap.bills[0];
  return (
    <section data-screen="S8" class="stack">
      <ScreenHead title={t('split_title')} back={() => go('home')} />
      <BillBreakdown bill={bill ?? null} />
      <div class="row-btns">
        <Button onClick={() => go('hours')}>{t('fix_hours')}</Button>
        <Button onClick={() => go('hours?mode=duty')}>{t('fix_percent')}</Button>
        {bill && <Button onClick={() => go('bill-check/' + bill.id)}>{t('bill_check_title')}</Button>}
      </div>
    </section>
  );
}
