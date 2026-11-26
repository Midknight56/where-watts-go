import { useState } from 'preact/hooks';
import type { HoursItem } from '@shared/logic/hoursMatch';
import bounds from '@shared/schemas/domain_enums.json';
import { app, cloudOpen, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import { readHours, textOptions, useTextReadUnavailable, type AnswerSide } from '../logic/requests';
import { BottomAction, Button, Field, SourceChip, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { ReadModelMissing } from '../ui/modelCard';

export function HoursMissing({ name, readUnavailable }: { name: string; readUnavailable: boolean }) {
  return <article class="stack card" data-unread>
    <h2 class="pick-head">{name}</h2>
    <p>{t(readUnavailable ? 'hours_typed_fallback' : 'hours_missing')}</p>
  </article>;
}

export function Hours({ duty = false }: { duty?: boolean }) {
  const state = useWatts();
  const { snap, gate, online } = state;
  const [line, setLine] = useState('');
  const [changes, setChanges] = useState<Record<string, number>>({});
  const [picks, setPicks] = useState<HoursItem[]>([]);
  const [unread, setUnread] = useState<string[]>([]);
  const [suggestions, setSuggestions] = useState<Array<{ id: string; item: HoursItem }>>([]);
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const canRead = !duty && (gate.kind === 'available' || online && cloudOpen());
  const readUnavailable = useTextReadUnavailable([line, ...snap.things.map(row => row.name)].join('\n'), state);
  const field = duty ? 'duty_percent' : 'hours_per_day';
  const { minimum, maximum } = bounds.$defs[field];

  async function read() {
    const names = snap.things.map(row => row.name);
    if (!line.trim() || busy) return;
    setBusy(true);
    setMessage('');
    try {
      const result = await readHours(app.hybrid.router, line, names, await textOptions([line, ...names].join('\n')), setMessage);
      setSide(result.matched.length || result.pick.length ? result.side : null);
      setSuggestions(result.matched.flatMap(item => {
        const rows = snap.things.filter(row => row.name === item.thing_name);
        return rows.length === 1 ? [{ id: rows[0]!.id, item }] : [];
      }));
      setPicks([...result.pick, ...result.matched.filter(item => names.indexOf(item.thing_name) !== names.lastIndexOf(item.thing_name))]);
      setUnread(result.unread);
      app.telemetry.log('hours_match', { matched: result.matched.length, pick: result.pick.length, refused: result.refused.length });
    } catch { setSide(null); setSuggestions([]); setPicks([]); setUnread([]); }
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
      <ScreenHead title={t(duty ? 'fix_percent' : 'hours_title')} back={() => go('home')} />
      {!snap.things.length && <p>{t('no_things')}</p>}
      {canRead && snap.things.length > 0 && <>
        <Field id="hours-line" label={t('hours_title')}>
          <textarea id="hours-line" class="input" value={line} placeholder={t('hours_example')} onInput={e => setLine(e.currentTarget.value)} />
        </Field>
        <Button disabled={busy || !line.trim()} onClick={() => void read()}>{t('read_hours')}</Button>
        {readUnavailable && <ReadModelMissing onType={() => document.getElementById(snap.things[0]!.id)?.focus()} />}
        <SourceChip source={side} />
        {suggestions.map(({ id, item }, index) => (
          <Button key={index} onClick={() => {
            setChanges({ ...changes, [id]: item.hours_per_day });
            setSuggestions(suggestions.filter((_, i) => i !== index));
          }}>{t('hours_suggest_confirm', { thing: item.thing_name, hours: item.hours_per_day })}</Button>
        ))}
        {/* A typed name that is none of the things (or fits two): the user says which one. A button never carries the
            hours, so it cannot read as the app's own choice. */}
        {picks.map((item, index) => {
          const drop = () => setPicks(picks.filter((_, i) => i !== index));
          return (
            <article key={index} class="stack card" data-pick>
              <h2 class="pick-head">{t('hours_pick_head', { thing: item.thing_name, hours: item.hours_per_day })}</h2>
              <p>{t('hours_pick_ask')}</p>
              {snap.things.map(row => (
                <Button key={row.id} onClick={() => { setChanges({ ...changes, [row.id]: item.hours_per_day }); drop(); }}>{row.name}</Button>
              ))}
              <Button onClick={drop}>{t('hours_pick_none')}</Button>
            </article>
          );
        })}
        {/* A thing the line names with no hours is shown and asked for, until its slider is moved. */}
        {unread.filter(name => !snap.things.some(row => row.name === name && changes[row.id] !== undefined)).map(name => (
          <HoursMissing key={name} name={name} readUnavailable={readUnavailable} />
        ))}
      </>}
      {!canRead && !duty && snap.things.length > 0 && readUnavailable &&
        <ReadModelMissing onType={() => document.getElementById(snap.things[0]!.id)?.focus()} />}
      {message && !readUnavailable && <p role="status">{message}</p>}
      {!duty && snap.things.length > 0 && <p>{t('hours_typed_fallback')}</p>}
      {snap.things.map(row => (
        <Field key={row.id} id={row.id} label={row.name} hint={t(duty ? 'percent_value' : 'hour_value', {
          hours: changes[row.id] ?? row[field], percent: changes[row.id] ?? row[field],
        })}>
          <input id={row.id} class="input flush" type="range" min={minimum} max={maximum} step="any"
            value={changes[row.id] ?? row[field]} onInput={e => setChanges({ ...changes, [row.id]: e.currentTarget.valueAsNumber })} />
        </Field>
      ))}
      {snap.things.length > 0 && <BottomAction><Button kind="main" disabled={busy || !Object.keys(changes).length} onClick={() => void save()}>{t('save')}</Button></BottomAction>}
    </section>
  );
}
