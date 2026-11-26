import { useEffect, useState } from 'preact/hooks';
import type { CutText } from '@shared/logic/slots';
import { checkCutTip } from '@shared/logic/writing';
import { allInRate, formatWholeCost, periodDays, savings } from '@shared/logic/watts';
import { app, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import { textOptions, writeCuts, type AnswerSide } from '../logic/requests';
import { energyNumber } from '../logic/watts';
import { cutLines } from '../logic/wording';
import { Button, Field, SourceChip, t, Select } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';

export function CutList() {
  const { snap } = useWatts();
  const repo = app.repo;
  const [draft, setDraft] = useState<CutText | null>(null);
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [done, setDone] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [swapId, setSwapId] = useState('');
  const [watts, setWatts] = useState('');
  const bill = snap.bills[0] ?? null;
  const currency = String(snap.workspace?.currency ?? 'USD');
  const lines = cutLines(snap.things, bill, currency);
  const names = lines.map(line => line.thing_name);
  const tip = draft && checkCutTip(draft, names) ? draft.text : null;
  const days = bill && periodDays(bill.period_start, bill.period_end);
  const swapThing = snap.things.find(row => row.id === swapId);
  const swap = bill && days && swapThing && watts ? savings(swapThing, { kind: 'lower_watts', watts: Number(watts) }, days, allInRate(bill)) : null;

  useEffect(() => {
    let active = true;
    if (bill) void repo.cutStatus(bill.id).then(value => { if (active) setDone(value); }).catch(() => undefined);
    return () => { active = false; };
  }, [repo, bill?.id]);

  async function write() {
    setBusy(true);
    setMessage('');
    setDraft(null);
    setSide(null);
    try {
      let reported: AnswerSide | undefined;
      const proposed = await writeCuts(app.hybrid.router, names, await textOptions(names.join('\n')), source => { reported = source; }, setMessage);
      const source = proposed.length ? reported : 'builtin';
      setDraft(proposed[0] ?? null);
      setSide(reported ?? null);
      if (source && source !== 'unknown') app.telemetry.log('cut_write', { count: lines.length, source });
    } finally { setBusy(false); }
  }

  return (
    <section data-screen="S9" class="stack">
      <ScreenHead title={t('cut_list_title')} back={() => go('home')} />
      {!lines.length && <p>{t('cut_empty')}</p>}
      {lines.length > 0 && <>
        <p class="small">{t('estimate_notice')}</p>
        <Button class="fit" disabled={busy} onClick={() => void guarded(write)}><Icon name="edit_note" />{t(busy ? 'writing' : 'write')}</Button>
        {message && <p role="status">{message}</p>}
        {tip && <div class="stack"><p>{tip}</p><SourceChip source={side} /></div>}
        {lines.map(line => (
          <article key={line.id} class="stack card">
            <h2 class="card-head"><Icon name="content_cut" />{line.thing_name}</h2>
            <p>{line.text}</p>
            <Button kind="main" aria-pressed={done.includes(line.id)} onClick={async () => {
              const next = await guarded(() => repo.toggleCut(bill!.id, line.id));
              if (next) {
                setDone(next);
                if (next.includes(line.id)) app.telemetry.log('cut_done', { kind: 'one_hour_less' });
              }
            }}><Icon name="check" />{t(done.includes(line.id) ? 'cut_undone' : 'mark_done')}</Button>
          </article>
        ))}
        <h2>{t('cut_lower_watts')}</h2>
        <Field id="cut-thing" label={t('thing_name')}>
          <Select id="cut-thing" value={swapId} onChange={e => setSwapId(e.currentTarget.value)}>
            <option value="">{t('hours_pick')}</option>
            {snap.things.map(row => <option key={row.id} value={row.id}>{row.name}</option>)}
          </Select>
        </Field>
        <Field id="swap-watts" label={t('replacement')}>
          <input id="swap-watts" class="input" type="number" min="0.1" step="any" value={watts} onInput={e => setWatts(e.currentTarget.value)} />
        </Field>
        {swap?.cost && <p>{t('saving', { energy: t('energy_kwh', { kwh: energyNumber(swap.kwh) }), money: formatWholeCost(swap.cost, currency) })}</p>}
      </>}
    </section>
  );
}
