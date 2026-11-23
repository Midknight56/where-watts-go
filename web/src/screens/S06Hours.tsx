import { useState } from 'preact/hooks';
import type { HoursItem } from '@shared/logic/hoursMatch';
import bounds from '@shared/schemas/domain_enums.json';
import { app, cloudOpen, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import { readHours, textOptions, type AnswerSide } from '../logic/requests';
import { Button, Field, SourceChip, t } from '../ui/parts';

export function Hours({ duty = false }: { duty?: boolean }) {
  const { snap, gate, online } = useWatts();
  const [line, setLine] = useState('');
  const [changes, setChanges] = useState<Record<string, number>>({});
  const [picks, setPicks] = useState<HoursItem[]>([]);
  const [suggestions, setSuggestions] = useState<Array<{ id: string; item: HoursItem }>>([]);
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [busy, setBusy] = useState(false);
  const canRead = !duty && (gate.kind === 'available' || online && cloudOpen());
  const field = duty ? 'duty_percent' : 'hours_per_day';
  const { minimum, maximum } = bounds.$defs[field];

  async function read() {
    const names = snap.things.map(row => row.name);
    if (!line.trim() || busy) return;
    setBusy(true);
    try {
      const result = await readHours(app.hybrid.router, line, names, await textOptions([line, ...names].join('\n')));
      setSide(result.matched.length || result.pick.length ? result.side : null);
      setSuggestions(result.matched.flatMap(item => {
        const rows = snap.things.filter(row => row.name === item.thing_name);
        return rows.length === 1 ? [{ id: rows[0]!.id, item }] : [];
      }));
      setPicks([...result.pick, ...result.matched.filter(item => names.indexOf(item.thing_name) !== names.lastIndexOf(item.thing_name))]);
      app.telemetry.log('hours_match', { matched: result.matched.length, pick: result.pick.length, refused: result.refused.length });
    } catch { setSide(null); setSuggestions([]); setPicks([]); }
    finally { setBusy(false); }
  }

  async function save() {
    setBusy(true);
    const repo = app.repo;
    const saved = await guarded(async () => {
      await repo.updateUsage(field, changes);
      return true;
    });
    setBusy(false);
    if (saved && repo === app.repo) go('home');
  }

  return (
    <section data-screen="S6" class="stack">
      <Button small class="backbtn" onClick={() => go('home')}>{t('common.back')}</Button>
      <h1 class="title">{t(duty ? 'fix_percent' : 'hours_title')}</h1>
      {!snap.things.length && <p>{t('no_things')}</p>}
      {canRead && snap.things.length > 0 && <>
        <Field id="hours-line" label={t('hours_title')}>
          <textarea id="hours-line" class="input" value={line} placeholder={t('hours_example')} onInput={e => setLine(e.currentTarget.value)} />
        </Field>
        <Button disabled={busy || !line.trim()} onClick={() => void read()}>{t('read_hours')}</Button>
        <SourceChip source={side} />
        {suggestions.map(({ id, item }, index) => (
          <Button key={index} onClick={() => {
            setChanges({ ...changes, [id]: item.hours_per_day });
            setSuggestions(suggestions.filter((_, i) => i !== index));
          }}>{item.thing_name} Ãƒâ€šÃ‚Â· {t('hour_value', { hours: item.hours_per_day })} Ãƒâ€šÃ‚Â· {t('confirm')}</Button>
        ))}
        {picks.map((item, index) => (
          <Field key={index} id={'pick-' + index} label={item.thing_name} hint={t('hour_value', { hours: item.hours_per_day })}>
            <select id={'pick-' + index} class="input" onChange={e => {
              if (!e.currentTarget.value) return;
              setChanges({ ...changes, [e.currentTarget.value]: item.hours_per_day });
              setPicks(picks.filter((_, i) => i !== index));
            }}>
              <option value="">{t('hours_pick')}</option>
              {snap.things.map(row => <option key={row.id} value={row.id}>{row.name}</option>)}
            </select>
          </Field>
        ))}
      </>}
      {!duty && snap.things.length > 0 && <p>{t('hours_typed_fallback')}</p>}
      {snap.things.map(row => (
        <Field key={row.id} id={row.id} label={row.name} hint={t(duty ? 'percent_value' : 'hour_value', {
          hours: changes[row.id] ?? row[field], percent: changes[row.id] ?? row[field],
        })}>
          <input id={row.id} class="input flush" type="range" min={minimum} max={maximum} step="any"
            value={changes[row.id] ?? row[field]} onInput={e => setChanges({ ...changes, [row.id]: e.currentTarget.valueAsNumber })} />
        </Field>
      ))}
      {snap.things.length > 0 && <Button kind="main" disabled={busy || !Object.keys(changes).length} onClick={() => void save()}>{t('save')}</Button>}
    </section>
  );
}
