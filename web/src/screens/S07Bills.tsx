import { useRef, useState } from 'preact/hooks';
import type { Attachment } from '@kit';
import { formatBillPeriod } from '@shared/logic/display';
import { app, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import { billError, emptyBill, typedBill } from '../logic/bill';
import { filePhoto, photoUrl, readBill, type AnswerSide } from '../logic/requests';
import { billAmount, energyNumber } from '../logic/watts';
import { BottomAction, Button, Field, SourceChip, t } from '../ui/parts';
import { ListCard, ListRow, ScreenHead } from '../ui/frame';
import { useCamera } from './S04AddThing';

const fields = [
  { key: 'period_start', word: 'bill_period_start', type: 'date', required: true },
  { key: 'period_end', word: 'bill_period_end', type: 'date', required: true },
  { key: 'kwh_billed', word: 'bill_energy', type: 'number', required: true },
  { key: 'total_amount', word: 'bill_total', type: 'number', required: true },
  { key: 'fixed_charges', word: 'bill_fixed', type: 'number' },
  { key: 'prev_reading', word: 'bill_previous_reading', type: 'number' },
  { key: 'curr_reading', word: 'bill_current_reading', type: 'number' },
] as const;
const privateFields = { customer_name: 'note_name', account_number: 'note_account', service_address: 'service_address' } as const;

export function Bills() {
  const { snap, gate } = useWatts();
  const camera = useCamera();
  const file = useRef<HTMLInputElement>(null);
  const [mode, setMode] = useState<'typed' | 'paste' | 'photo' | null>(null);
  const [values, setValues] = useState(emptyBill);
  const [details, setDetails] = useState({ customer_name: '', account_number: '', service_address: '' });
  const [source, setSource] = useState('');
  const [image, setImage] = useState<Attachment | null>(null);
  const [quotes, setQuotes] = useState<Partial<Record<keyof typeof emptyBill, string>>>({});
  const [message, setMessage] = useState<string | null>(null);
  const [checked, setChecked] = useState(false);
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [busy, setBusy] = useState(false);

  function open(next: typeof mode) {
    setMode(next);
    setSide(null);
    setMessage(null);
    setQuotes({});
    setImage(null);
    setChecked(false);
  }

  async function read(text: string, photo?: Attachment) {
    setBusy(true);
    setSide(null);
    try {
      const result = await readBill(app.hybrid.router, text, photo);
      if (!result?.ok) {
        setMessage(result ? billError(result.reason) : t('no_model_bill'));
        return;
      }
      setValues(Object.fromEntries(Object.entries(emptyBill).map(([key]) => {
        const name = key as keyof typeof emptyBill;
        const value = result.bill[name];
        return [key, value === null ? '' : name === 'total_amount' || name === 'fixed_charges' ? String(Number(value) / 100) : String(value)];
      })) as typeof emptyBill);
      setQuotes(result.bill.quotes);
      setSide(result.side);
      setMessage(result.flag ? t(result.flag) : result.refused.length ? t('required_fields') : null);
    } catch {
      setMessage(t('no_model_bill'));
    } finally { setBusy(false); }
  }

  async function take(photo: File) {
    open('photo');
    setBusy(true);
    try {
      const attachment = await filePhoto(photo);
      setImage(attachment);
      await read('', attachment);
    } catch { setMessage(t('no_model_bill')); setBusy(false); }
  }

  async function save() {
    if (!mode || busy) return;
    const parsed = typedBill(values);
    if (!parsed.ok) { setMessage(billError(parsed.reason)); return; }
    if (parsed.flag && !checked) {
      setMessage(t(parsed.flag));
      setChecked(true);
      return;
    }
    setBusy(true);
    try {
      const saved = await guarded(async () => {
        await app.repo.putBill({
          ...parsed.bill, id: crypto.randomUUID(), split: null, ...details,
          ...(mode === 'paste' && source ? { bill_text: source } : {}),
          ...(image ? { bill_picture: image } : {}),
        });
        return true;
      });
      if (saved) {
        app.telemetry.log('bill_add', { source: mode, kind: parsed.bill.reading_kind });
        setValues(emptyBill);
        setDetails({ customer_name: '', account_number: '', service_address: '' });
        setSource('');
        open(null);
      }
    } finally { setBusy(false); }
  }

  return (
    <section data-screen="S7" class="stack">
      <ScreenHead title={t('bills_title')} />
      <p class="small">{t('bill_on_device')}</p>
      <div class="row-btns">
        {camera && <Button disabled={busy} onClick={() => file.current?.click()}>{t('label_photo')}</Button>}
        <Button disabled={busy} aria-pressed={mode === 'paste'} onClick={() => open('paste')}>{t('bill_paste')}</Button>
        <Button disabled={busy} aria-pressed={mode === 'typed'} onClick={() => open('typed')}>{t('bill_type')}</Button>
      </div>
      <input ref={file} hidden type="file" accept="image/jpeg,image/png,image/webp" capture="environment"
        onChange={e => { const photo = e.currentTarget.files?.[0]; e.currentTarget.value = ''; if (photo) void take(photo); }} />
      {mode === 'paste' && <>
        <Field id="bill-text" label={t('bill_paste')}>
          <textarea id="bill-text" class="input" value={source} onInput={e => setSource(e.currentTarget.value)} />
        </Field>
        {gate.kind === 'available' ? <Button disabled={busy || !source.trim()} onClick={() => void read(source)}>{t('read_bill')}</Button>
          : <p>{t('no_model_bill')}</p>}
      </>}
      {mode === 'photo' && image && <img src={photoUrl(image)} alt={t('bill_on_device')} class="crop-preview" />}
      {busy && <p role="status">{t('common.reading')}</p>}
      {message && <p role="status">{message}</p>}
      <SourceChip source={side} />
      {mode && <form id="bill-form" class="stack" onSubmit={e => { e.preventDefault(); void save(); }}>
        {fields.map(({ key, word, type, ...control }) => (
          <Field key={key} id={key} label={t(word)} hint={quotes[key] ?? (type === 'date' ? t('date_hint') : undefined)}>
            <input id={key} class="input" {...(type === 'date'
              ? { type: 'text', placeholder: t('date_hint'), maxLength: 10 }
              : { type: 'number', step: 'any' })}
              value={values[key]} required={'required' in control}
              onInput={e => { setValues({ ...values, [key]: e.currentTarget.value }); setQuotes({ ...quotes, [key]: undefined }); setChecked(false); }} />
          </Field>
        ))}
        <Field id="reading-kind" label={t('bill_reading_kind')} hint={quotes.reading_kind}>
          <select id="reading-kind" class="input" value={values.reading_kind} onChange={e => setValues({ ...values, reading_kind: e.currentTarget.value as typeof values.reading_kind })}>
            {(['unknown', 'read', 'estimated'] as const).map(kind => <option key={kind} value={kind}>{t(`reading_kind_${kind}`)}</option>)}
          </select>
        </Field>
        {Object.entries(privateFields).map(([key, word]) => (
          <Field key={key} id={key} label={t(word)}>
            <input id={key} class="input" value={details[key as keyof typeof details]} onInput={e => setDetails({ ...details, [key]: e.currentTarget.value })} />
          </Field>
        ))}
      </form>}
      {mode && <BottomAction><Button type="submit" form="bill-form" kind="main" disabled={busy}>{t(checked ? 'confirm' : 'save')}</Button></BottomAction>}
      {snap.bills.map(bill => (
        <article key={bill.id} class="stack card">
          <h2>{formatBillPeriod(bill)}</h2>
          <p>{t('bill_amount', { energy: t('energy_kwh', { kwh: energyNumber(bill.kwh_billed) }), money: billAmount(bill, String(snap.workspace?.currency ?? 'USD')) })}</p>
          <div class="row-btns">
            <Button onClick={() => go('split/' + bill.id)}>{t('split_action')}</Button>
            <Button onClick={() => go('bill-check/' + bill.id)}>{t('bill_check_title')}</Button>
          </div>
        </article>
      ))}
      {!mode && !snap.bills.length && <p>{t('no_bills')}</p>}
      <ListCard>
        <ListRow name={t('rates_title')} lead="receipt_long" onClick={() => go('rates')} />
      </ListCard>
    </section>
  );
}
