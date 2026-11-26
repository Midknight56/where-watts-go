import { useEffect, useState } from 'preact/hooks';
import { formatBillDate, formatReadingsTable } from '@shared/logic/display';
import type { NoteText } from '@shared/logic/slots';
import { app, cloudOpen, guarded, toast } from '../app/core';
import { go, useWatts } from '../app/route';
import { billCheckView } from '../logic/meter';
import { writeProviderNote, type AnswerSide } from '../logic/requests';
import { noteView } from '../logic/wording';
import { Button, Field, SourceChip, t } from '../ui/parts';
import { ScreenHead } from '../ui/frame';

export function Note({ id }: { id?: string }) {
  const { snap } = useWatts();
  const bill = id ? snap.bills.find(row => row.id === id) : snap.bills[0];
  const [name, setName] = useState('');
  const [account, setAccount] = useState('');
  const [draft, setDraft] = useState<{ id: string | undefined; request: string } | null>(null);
  const [manual, setManual] = useState<Partial<NoteText> | null>(null);
  const [message, setMessage] = useState('');
  const [side, setSide] = useState<AnswerSide | null>(null);
  const [busy, setBusy] = useState(false);
  const [loading, setLoading] = useState(!!bill);
  const kind = bill && billCheckView(bill, snap.readings).differs ? 'readings_differ' : 'estimated';
  const view = noteView(kind, draft?.id === bill?.id ? draft?.request ?? null : null, {
    NAME: name, ACCOUNT: account, BILL_DATE: bill ? formatBillDate(bill) : undefined,
    READINGS_TABLE: formatReadingsTable(snap.readings, bill?.period_end),
  });
  const subject = manual?.subject ?? view.subject;
  const body = manual?.body ?? (view.canCopy ? view.body : '');
  const canCopy = manual ? !!(subject.trim() && body.trim()) : view.canCopy;

  useEffect(() => {
    if (!bill) return;
    let active = true;
    setLoading(true);
    void app.repo.billDetails(bill.id).then(row => {
      if (active) { setName(row?.customer_name ?? ''); setAccount(row?.account_number ?? ''); }
    }).catch(() => undefined).finally(() => { if (active) setLoading(false); });
    return () => { active = false; };
  }, [bill?.id]);

  async function write() {
    setBusy(true);
    setSide(null);
    setDraft(null);
    setMessage('');
    try {
      const next = await writeProviderNote(app.hybrid.router, kind, cloudOpen() ? {} : { mode: 'ONLY_ON_DEVICE' }, setSide, words => {
        setMessage(words);
        setManual(current => current ?? {});
      });
      setDraft(next ? { id: bill?.id, request: next } : null);
      if (next) setManual(null);
    } finally { setBusy(false); }
  }

  async function exportNote(action: 'copy' | 'share') {
    if (!canCopy) return;
    const text = [subject, body].join('\n\n');
    try {
      if (action === 'share' && navigator.share) await navigator.share({ title: subject, text: body });
      else {
        await navigator.clipboard.writeText(text);
        toast(t('note_copied'));
      }
      app.telemetry.log('note_export', { action });
    } catch (error) {
      if (!(error instanceof DOMException && error.name === 'AbortError')) toast(t('common.retry'));
    }
  }

  return (
    <section data-screen="S12" class="stack">
      <ScreenHead title={t('note_title')} back={() => go(bill ? 'bill-check/' + bill.id : 'bill-check')} />
      <Field id="provider-name" label={t('note_name')}>
        <input class="input" id="provider-name" value={name} disabled={loading} onInput={e => setName(e.currentTarget.value)} />
      </Field>
      <Field id="provider-account" label={t('note_account')}>
        <input class="input" id="provider-account" value={account} disabled={loading} onInput={e => setAccount(e.currentTarget.value)} />
      </Field>
      <Button disabled={!bill || busy} onClick={() => void guarded(write)}>{t(busy ? 'writing' : 'write')}</Button>
      {message && <p role="status">{message}</p>}
      {!manual && view.message && <p role="status">{view.message}</p>}
      {manual ? <>
        <Field id="provider-subject" label={t('note_subject_label')}>
          <input class="input" id="provider-subject" value={subject} onInput={e => setManual({ ...manual, subject: e.currentTarget.value })} />
        </Field>
        <Field id="provider-body" label={t('note_body_label')}>
          <textarea class="input" id="provider-body" value={body} onInput={e => setManual({ ...manual, body: e.currentTarget.value })} />
        </Field>
      </> : <article class="card stack">
        <h2>{view.subject}</h2>
        {view.usedDraft && <SourceChip source={side} />}
        {view.canCopy && <p class="pre-line">{view.body}</p>}
      </article>}
      <div class="row-btns">
        <Button disabled={!canCopy} onClick={() => void exportNote('copy')}>{t('copy')}</Button>
        <Button disabled={!(manual ? canCopy : view.canShare) || !navigator.share} onClick={() => void exportNote('share')}>{t('share')}</Button>
      </div>
    </section>
  );
}
