import { useEffect, useRef, useState } from 'preact/hooks';
import { pickTypical, typicalHeader, typicalRows } from '@shared/logic/typical';
import duty from '@shared/rules/duty.json';
import { app, cloudOpen, guarded, useApp } from '../app/core';
import { go } from '../app/route';
import type { Thing } from '../data/repo';
import { labelOptions, readLabel, typicalSummary } from '../logic/label';
import { deviceImageReady, filePhoto, isIOS, iphonePhotoEnabled, photoConsent, readLabelPhoto, textOptions, thingsLimit, useTextReadUnavailable } from '../logic/requests';
import { Button, Field, SourceChip, t, Select } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { ReadModelMissing } from '../ui/modelCard';
import { facts, ThingForm } from './S05Thing';

const defaultDuty = (name: string) => duty.rows.find(row =>
  row.thing.toLowerCase() === name.trim().toLowerCase())?.duty_percent ?? duty.default.duty_percent;

const blank = (): Thing => ({
  id: crypto.randomUUID(), name: '', watts: null, volts: null, amps: null, kwh_per_year: null, quotes: {},
  source: 'typed', side: 'none', hours_per_day: 1, duty_percent: duty.default.duty_percent, at: new Date().toISOString(),
});

export function useCamera() {
  const { gate } = useApp();
  const [ready, setReady] = useState(false);
  useEffect(() => {
    let active = true;
    if (gate.kind !== 'available') setReady(false);
    else void deviceImageReady().then(value => { if (active) setReady(value); }).catch(() => {});
    return () => { active = false; };
  }, [gate.kind]);
  return ready;
}

export function AddThing() {
  const [mode, setMode] = useState<'type' | 'typical' | null>(null);
  const [thing, setThing] = useState(blank);
  const [version, refresh] = useState(0);
  const [words, setWords] = useState('');
  const [fromPhoto, setFromPhoto] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [side, setSide] = useState<'device' | 'cloud' | 'unknown' | null>(null);
  const file = useRef<HTMLInputElement>(null);
  const state = useApp();
  const { gate, online } = state;
  const camera = useCamera();
  const iphone = isIOS();
  const cloudPhoto = iphone && online && cloudOpen() && iphonePhotoEnabled();
  const photo = labelOptions({ kind: camera ? 'available' : 'unavailable' }, cloudPhoto).includes('photo');
  const textUnavailable = useTextReadUnavailable(words, state);
  const readUnavailable = mode === 'type' ? textUnavailable : gate.kind !== 'available' && !(online && cloudOpen());

  function openType() {
    setMode('type');
    setThing(blank());
    refresh(version + 1);
    setSide(null);
    setMessage(null);
  }

  function typeManually() {
    if (mode === 'type') document.getElementById('thing-name')?.focus();
    else openType();
  }

  async function take(image: File) {
    if (busy) return;
    setBusy(true);
    setMode('type');
    setSide(null);
    try {
      const attachment = await filePhoto(image);
      const text = await readLabelPhoto(app.hybrid.router, attachment, iphone, { cloud: cloudPhoto, ask: photoConsent(attachment), onSide: setSide });
      setWords(text ?? '');
      setFromPhoto(!!text);
      setMessage(t(text ? 'label_text_confirm' : 'no_model_label'));
    } catch {
      setMessage(t('no_model_label'));
    } finally { setBusy(false); }
  }

  async function read() {
    if (!words.trim() || busy) return;
    setBusy(true);
    try {
      const result = await readLabel(app.hybrid.router, words, await textOptions(words));
      const next = blank();
      for (const { key } of facts) {
        const fact = result.facts[key];
        if (fact) { next[key] = fact.value; next.quotes[key] = fact.quote; }
      }
      if (Object.keys(next.quotes).length) {
        next.source = 'label';
        next.side = result.side === 'unknown' ? 'none' : result.side;
      }
      setThing(next);
      refresh(version + 1);
      setSide(Object.keys(next.quotes).length ? result.side : null);
      setFromPhoto(false);
      setMessage(result.flag ?? (result.refused.length ? t('label_value_refused') : next.source === 'typed' ? t('no_model_label') : null));
      app.telemetry.log('label_check', { outcome: result.flag ? 'check' : result.refused.length || next.source === 'typed' ? 'refused' : 'accepted' });
    } catch {
      setMessage(t('no_model_label'));
    } finally { setBusy(false); }
  }

  return (
    <section data-screen="S4" class="stack">
      <ScreenHead title={t('thing_add_title')} back={() => go('home')} />
      <div class="row-btns">
        {photo && <Button disabled={busy} onClick={() => file.current?.click()}>{t('label_photo')}</Button>}
        <Button disabled={busy} aria-pressed={mode === 'type'} onClick={openType}>{t('label_type')}</Button>
        <Button disabled={busy} aria-pressed={mode === 'typical'} onClick={() => { setMode('typical'); setThing(blank()); refresh(version + 1); setSide(null); setMessage(null); }}>{t('label_typical')}</Button>
      </div>
      <input ref={file} hidden type="file" accept="image/jpeg,image/png,image/webp" capture="environment"
        onChange={e => { const image = e.currentTarget.files?.[0]; e.currentTarget.value = ''; if (image) void take(image); }} />
      {!mode && !photo && <p>{t('label_no_model')}</p>}
      {mode === 'type' && <>
        <Field id="label-words" label={t('label_type')}>
          <textarea id="label-words" class="input" value={words} onInput={e => setWords(e.currentTarget.value)} />
        </Field>
        {(gate.kind === 'available' || online && cloudOpen() || fromPhoto) && (
          <Button disabled={busy || !words.trim()} onClick={() => void read()}>{t(fromPhoto ? 'confirm' : 'read_label')}</Button>
        )}
      </>}
      {readUnavailable && <ReadModelMissing onType={typeManually} />}
      {mode === 'typical' && <>
        <p>{typicalHeader()}</p>
        <p>{t('source_typical')}</p>
        <Field id="typical" label={t('label_typical')}>
          <Select id="typical" onChange={e => {
            const value = pickTypical(e.currentTarget.value);
            if (!value) { setThing(blank()); return; }
            const { hours_per_month, hours_per_day, ...fields } = value;
            setThing({ ...blank(), ...fields, hours_per_day: hours_per_day ?? 1,
              duty_percent: defaultDuty(fields.name) });
            refresh(version + 1);
          }}>
            <option value="">{t('label_typical')}</option>
            {typicalRows().map(row => <option key={row.id} value={row.id}>{row.name}</option>)}
          </Select>
        </Field>
        {thing.source === 'typical' && (() => {
          const summary = typicalSummary(typicalRows().find(row => row.name === thing.name)?.id ?? '');
          return summary && <p>{summary.watts} {summary.hours} {summary.sourceLine}</p>;
        })()}
      </>}
      {busy && <p role="status">{t('common.reading')}</p>}
      {message && !(readUnavailable && message === t('label_value_refused')) && <p role="status">{message}</p>}
      <SourceChip source={side} />
      {!busy && (mode === 'type' || thing.source === 'typical') && <ThingForm key={version} thing={thing} defaultDuty={defaultDuty} onSave={async value => {
        const limit = thingsLimit();
        const saved = await guarded(() => app.repo.putThing(value, limit));
        if (saved) {
          app.telemetry.log('thing_add', { source: value.source });
          go('thing/' + value.id);
        }
        return saved !== false;
      }} />}
    </section>
  );
}
