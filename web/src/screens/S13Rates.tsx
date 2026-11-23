import { useEffect, useRef, useState } from 'preact/hooks';
import type { Job } from '@kit';
import { app, guarded } from '../app/core';
import { go, useWatts } from '../app/route';
import { rateQueue, submitRates, type AnswerSide } from '../logic/requests';
import { Button, Field, SourceChip, t } from '../ui/parts';

export function rateCardSide(id: string, rows: Job[]): AnswerSide | undefined {
  const job = rows.find(row => {
    if (row.status !== 'done' || !row.result || typeof row.result !== 'object' || Array.isArray(row.result)) return false;
    const ids = row.result.ids;
    return Array.isArray(ids) && ids.includes(id);
  });
  const result = job?.result;
  if (!result || typeof result !== 'object' || Array.isArray(result)) return undefined;
  const side = result.side;
  return side === 'device' || side === 'cloud' || side === 'unknown' ? side : undefined;
}

export function Rates() {
  const { snap, online } = useWatts();
  const [text, setText] = useState('');
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [jobs, setJobs] = useState<Job[]>([]);
  const queue = rateQueue();
  const picker = useRef<HTMLInputElement>(null);
  const rows = jobs.filter(row => row.status !== 'removed' && row.sourceVersion === snap.workspace?.id);

  function cardSide(id: string): AnswerSide | undefined {
    return rateCardSide(id, rows);
  }

  useEffect(() => queue ? queue.jobs.subscribe(setJobs) : undefined, [queue]);

  async function load(file: File) {
    try {
      const content = await file.text();
      if (!content.trim() || content.includes(String.fromCharCode(0))) throw new Error();
      setText(content);
      setName(file.name);
      setMessage('');
    } catch { setMessage(t('rate_file_error')); }
  }

  async function submit() {
    setBusy(true);
    setMessage('');
    try {
      const result = await guarded(() => submitRates(text, name));
      if (result === 'queued') { setText(''); setName(''); }
      if (result === 'private') setMessage(t('rate_failed'));
    } finally { setBusy(false); }
  }

  return (
    <section data-screen="S13" class="stack">
      <Button small class="backbtn" onClick={() => go('home')}>{t('common.back')}</Button>
      <h1 class="title">{t('rates_title')}</h1>
      <h2>{t('rates_add')}</h2>
      <p>{t('rate_public')}</p>
      <Button onClick={() => picker.current?.click()}>{t('rates_file')}</Button>
      <input ref={picker} hidden type="file" accept=".txt,.csv,.md,text/plain,text/csv,text/markdown"
        onChange={e => { const file = e.currentTarget.files?.[0]; e.currentTarget.value = ''; if (file) void load(file); }} />
      <Field id="rate-schedule" label={t('rates_paste')}>
        <textarea id="rate-schedule" class="input" value={text} onInput={e => setText(e.currentTarget.value)} />
      </Field>
      <Button kind="main" disabled={busy || !text.trim()} onClick={() => void submit()}>{t(online ? 'read_schedule' : 'queue_schedule')}</Button>
      {message && <p role="status">{message}</p>}
      {rows.map(job => {
        if (job.status === 'done') {
          const result = job.result;
          return result && typeof result === 'object' && !Array.isArray(result) && result.count === 0
            ? <p key={job.id}>{t('rate_no_cards')}</p> : null;
        }
        const wait = job.status === 'waiting' || job.status === 'waiting_quota';
        const active = job.status === 'running';
        return (
          <div key={job.id} class="card stack">
            <p role="status">{t(active ? 'common.reading' : wait ? online ? 'ledger.waiting' : 'rates_queued' : 'rate_failed')}</p>
            {!active && <div class="row-btns">
              {online && <Button onClick={() => void guarded(() => queue!.queue.runNow(job.id))}>{t('common.retry')}</Button>}
              <Button onClick={() => void guarded(() => queue!.queue.remove(job.id))}>{t('common.cancel')}</Button>
            </div>}
          </div>
        );
      })}
      {!snap.cards.length && <p>{t('rates_empty')}</p>}
      {snap.cards.map(card => (
        <article key={card.id} class="card stack">
          <h2>{t(`rates_${card.topic}`)}</h2>
          <SourceChip source={cardSide(card.id)} />
          <blockquote>{card.quote}</blockquote>
          <p class="small">{card.source_name}</p>
        </article>
      ))}
    </section>
  );
}
