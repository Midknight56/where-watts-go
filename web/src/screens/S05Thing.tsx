import { useState } from 'preact/hooks';
import { energyPerDay, formatWholeCost, splitBill } from '@shared/logic/watts';
import bounds from '@shared/schemas/domain_enums.json';
import { app, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import type { Thing } from '../data/repo';
import { energyNumber } from '../logic/watts';
import { BottomAction, Button, Field, t } from '../ui/parts';
import { Icon, ScreenHead } from '../ui/frame';

export const facts = [
  { key: 'watts', word: 'watts', unit: 'watts_value' },
  { key: 'volts', word: 'volts', unit: 'volts_value' },
  { key: 'amps', word: 'amps', unit: 'amps_value' },
  { key: 'kwh_per_year', word: 'yearly_kwh', unit: 'year_value' },
] as const;

export function ThingForm({ thing, onSave, defaultDuty }: {
  thing: Thing; onSave: (value: Thing) => Promise<boolean>; defaultDuty?: (name: string) => number;
}) {
  const [value, change] = useState(thing);
  const [dutyEdited, setDutyEdited] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  async function save() {
    if (busy) return;
    if (!value.name.trim() || value.volts === 0 || value.amps === 0 || energyPerDay(value).kwh === null) {
      setError(t('required_fields'));
      return;
    }
    setBusy(true);
    try {
      if (await onSave({ ...value, name: value.name.trim() }) === false) setError(t('thing_limit'));
    } finally { setBusy(false); }
  }

  return (
    <>
    <form id="thing-form" class="stack" onSubmit={e => { e.preventDefault(); void save(); }}>
      <Field id="thing-name" label={t('thing_name')}>
        <input id="thing-name" class="input" value={value.name} maxLength={60} required
          onInput={e => {
            const name = e.currentTarget.value;
            change({ ...value, name, duty_percent: !dutyEdited && defaultDuty ? defaultDuty(name) : value.duty_percent });
          }} />
      </Field>
      {facts.map(({ key, word }) => (
        <Field key={key} id={key} label={t(word)} hint={value.quotes[key]}>
          <input id={key} class="input" type="number" step="any" value={value[key] ?? ''}
            min={key === 'watts' ? bounds.$defs.watts.minimum : 0}
            max={key === 'watts' ? bounds.$defs.watts.maximum : undefined}
            onInput={e => {
              const quotes = { ...value.quotes };
              delete quotes[key];
              const number = e.currentTarget.valueAsNumber;
              change({ ...value, [key]: Number.isFinite(number) ? number : null, quotes,
                source: Object.keys(quotes).length ? value.source : 'typed', side: Object.keys(quotes).length ? value.side : 'none' });
            }} />
        </Field>
      ))}
      <Field id="thing-hours" label={t('hours_per_day')}>
        <input id="thing-hours" class="input" type="number" step="any" required value={value.hours_per_day}
          min={bounds.$defs.hours_per_day.minimum} max={bounds.$defs.hours_per_day.maximum}
          onInput={e => change({ ...value, hours_per_day: e.currentTarget.valueAsNumber })} />
      </Field>
      <Field id="thing-duty" label={t('duty_percent')}>
        <input id="thing-duty" class="input" type="number" step="any" required value={value.duty_percent}
          min={bounds.$defs.duty_percent.minimum} max={bounds.$defs.duty_percent.maximum}
          onInput={e => { setDutyEdited(true); change({ ...value, duty_percent: e.currentTarget.valueAsNumber }); }} />
      </Field>
      {error && <p role="alert">{error}</p>}
    </form>
    <BottomAction><Button kind="main" type="submit" form="thing-form" disabled={busy}>{t('save')}</Button></BottomAction>
    </>
  );
}

export function ThingScreen({ id }: { id?: string }) {
  const { snap } = useWatts();
  const [editing, setEditing] = useState(false);
  const thing = id ? snap.things.find(row => row.id === id) : snap.things[0];
  const daily = thing && energyPerDay(thing);
  const cost = thing && splitBill([thing], snap.bills[0] ?? null).slices[0]?.cost;

  return (
    <section data-screen="S5" class="stack">
      <ScreenHead title={thing?.name ?? t('thing_title')} back={() => go('home')} />
      {!thing ? <Button onClick={() => go('add-thing')}>{t('add_thing')}</Button> :
        editing ? <ThingForm thing={thing} onSave={async value => {
          if (await guarded(() => app.repo.putThing(value))) setEditing(false);
          return true;
        }} /> : <>
          <dl class="fact-card">
            {facts.map(({ key, word, unit }) => thing[key] !== null && (
              <div key={key} class="fact">
                <dt class="fact-label">{t(word)}</dt>
                <dd class="fact-value">{t(unit, { value: energyNumber(thing[key]!) })}</dd>
                <dd class="fact-sub">{t(`source_${thing.quotes[key] ? thing.source : 'typed'}`)}</dd>
                {thing.quotes[key] && <dd class="fact-sub">{thing.quotes[key]}</dd>}
              </div>
            ))}
            <div class="fact"><dt class="fact-label">{t('hours_per_day')}</dt><dd class="fact-value">{t('hour_value', { hours: thing.hours_per_day })}</dd></div>
            <div class="fact"><dt class="fact-label">{t('duty_percent')}</dt><dd class="fact-value">{t('percent_value', { percent: thing.duty_percent })}</dd></div>
            {daily?.source === 'label_maximum' && <div class="fact"><dt class="fact-label">{t('label_maximum')}</dt><dd class="fact-value">{t('watts_value', { value: energyNumber(daily.watts!) })}</dd></div>}
            {daily?.kwh != null && <div class="fact"><dt class="fact-label">{t('bill_energy')}</dt><dd class="fact-value">{t('day_kwh', { kwh: energyNumber(daily.kwh) })}</dd></div>}
            {cost && <div class="fact money"><dt class="fact-label">{t('cost_month')}</dt><dd class="fact-value">{formatWholeCost(cost, String(snap.workspace?.currency ?? 'USD'))}</dd></div>}
          </dl>
          {cost && <p class="small">{t('estimate_notice')}</p>}
          <BottomAction><Button kind="main" onClick={() => setEditing(true)}><Icon name="edit" />{t('edit')}</Button></BottomAction>
        </>}
    </section>
  );
}
