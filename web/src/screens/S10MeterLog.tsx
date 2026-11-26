import { useRef, useState } from 'preact/hooks';
import { formatReadingsTable } from '@shared/logic/display';
import { app, cloudOpen, guarded } from '../app/core';
import { todayIso } from '../app/format';
import { go, useWatts } from '../app/route';
import { meterEntry } from '../logic/meter';
import { filePhoto, photoConsent, readMeterPhoto, type AnswerSide } from '../logic/requests';
import { energyNumber } from '../logic/watts';
import { BottomAction, Button, Field, SourceChip, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';
import { useCamera } from './S04AddThing';
import { ReadModelMissing } from '../ui/modelCard';

export function MeterLog() {
  const { snap, gate, online } = useWatts();
  const camera = useCamera();
  const cloud = online && cloudOpen();
  const file = useRef<HTMLInputElement>(null);
  const [at, setAt] = useState(todayIso);
  const [value, setValue] = useState('');
  const [source, setSource] = useState<'typed' | 'photo'>('typed');
  const [open, setOpen] = useState(false);
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const last = snap.readings[0] ?? null;
  const logLines = formatReadingsTable(snap.readings).split('\n');

  async function take(image: File) {
    setOpen(true);
    setSide(null);
    setBusy(true);
    setMessage(null);
    try {
      const attachment = await filePhoto(image);
      const result = await readMeterPhoto(app.hybrid.router, attachment, at, last, { cloud, ask: photoConsent(attachment), onSide: setSide });
      if (result?.ok) {
        setValue(String(result.reading.value));
        setSource('photo');
        setMessage(t(result.flag ? 'check_reading' : 'verify_photo'));
      } else {
        setValue('');
        setSource('typed');
        setMessage(t(result?.reason === 'lower' ? 'meter_lower' : 'meter_type'));
      }
    } catch { setMessage(t('meter_type')); }
    finally { setBusy(false); }
  }

  async function save() {
    const reading = { at, value: Number(value), source, id: crypto.randomUUID() };
    const check = meterEntry(reading, last);
    if (!check.ok) {
      setMessage(check.message);
      app.telemetry.log('meter_add', { source, outcome: 'refused' });
      return;
    }
    setBusy(true);
    try {
      const result = await guarded(() => app.repo.putReading(reading));
      if (!result) return;
      if (!result.ok) { setMessage(t(result.reason === 'lower' ? 'meter_lower' : 'required_fields')); return; }
      setMessage(check.message);
      setValue('');
      setSource('typed');
      setSide(null);
      setOpen(false);
      app.telemetry.log('meter_add', { source, outcome: result.flag ? 'check' : 'accepted' });
    } finally { setBusy(false); }
  }

  return (
    <section data-screen="S10" class="stack">
      <ScreenHead title={t('meter_title')} />
      <div class="row-btns">
        {(camera || cloud) && <Button disabled={busy} onClick={() => file.current?.click()}>{t('meter_snap')}</Button>}
        <Button disabled={busy} onClick={() => { setOpen(true); setMessage(null); }}>{t('meter_type')}</Button>
      </div>
      {gate.kind !== 'available' && !cloud &&
        <ReadModelMissing onType={() => { setOpen(true); setMessage(null); }} />}
      <input ref={file} hidden type="file" accept="image/jpeg,image/png,image/webp" capture="environment"
        onChange={e => { const image = e.currentTarget.files?.[0]; e.currentTarget.value = ''; if (image) void take(image); }} />
      {open && <form id="meter-form" class="stack" onSubmit={e => { e.preventDefault(); void save(); }}>
        <Field id="meter-date" label={t('meter_date')} hint={t('date_hint')}>
          <input id="meter-date" class="input" placeholder={t('date_hint')} maxLength={10} required value={at} onInput={e => setAt(e.currentTarget.value)} />
        </Field>
        <Field id="meter-value" label={t('meter_value')}>
          <input id="meter-value" class="input" type="number" min="0" step="any" required value={value}
            onInput={e => { setValue(e.currentTarget.value); setSource('typed'); setSide(null); }} />
        </Field>
      </form>}
      {open && <BottomAction><Button kind="main" type="submit" form="meter-form" disabled={busy || !value.trim()}>{t('save')}</Button></BottomAction>}
      {busy && <p role="status">{t('common.reading')}</p>}
      {message && <p role="status">{message}</p>}
      <SourceChip source={side} />
      {!last && !message && <p>{t('meter_first')}</p>}
      {snap.readings.map((row, index) => {
        const use = meterEntry(row, snap.readings[index + 1] ?? null);
        return (
          <article key={row.id} class="card stack">
            <strong>{logLines[index]}</strong>
            {use.ok && use.kwh !== null && <p>{t('meter_use_kwh', { kwh: energyNumber(use.kwh) })}</p>}
          </article>
        );
      })}
      {snap.bills.length > 0 && <Button onClick={() => go('bill-check')}>{t('bill_check_title')}</Button>}
    </section>
  );
}
