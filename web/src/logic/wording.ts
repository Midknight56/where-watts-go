import { builtinCut, builtinNote, fillCut, fillNote, type CutText, type NoteCase, type NoteText } from '@shared/logic/slots';
import { allInRate, periodDays, savings, type BillUse, type ThingUse } from '@shared/logic/watts';
import { t } from '../app/strings';

type CutThing = ThingUse & { name: string; id?: string };

export function cutLines(things: CutThing[], bill: BillUse | null, currency: string, draft: CutText[] = []) {
  const days = bill && periodDays(bill.period_start, bill.period_end);
  if (!days || !bill) return [];
  const rate = allInRate(bill);
  const names = things.map(thing => thing.name);
  return things.flatMap((thing, index) => {
    const saving = savings(thing, { kind: 'one_hour_less' }, days, rate);
    if (!saving?.cost || !saving.kwh) return [];
    const proposed = draft.find(cut => cut.thing_name === thing.name);
    const suggested = proposed && fillCut(proposed, names, saving, currency);
    const line = suggested?.ok ? suggested : fillCut(builtinCut(thing.name), names, saving, currency);
    return line.ok ? [{ id: thing.id ?? String(index), thing_name: thing.name, text: line.text!, kwh: saving.kwh, usedDraft: !!suggested?.ok }] : [];
  }).sort((a, b) => b.kwh - a.kwh).slice(0, 5);
}

export function noteView(kind: NoteCase, draft: NoteText | null, values: Parameters<typeof fillNote>[1]) {
  const fallback = builtinNote(kind);
  const proposed = draft && fillNote(draft, values);
  const filled = proposed?.ok ? proposed : fillNote(fallback, values);
  return {
    subject: filled.ok ? filled.subject! : fallback.subject,
    body: filled.ok ? filled.body! : fallback.body,
    canCopy: filled.ok, canShare: filled.ok, usedDraft: !!proposed?.ok,
    message: filled.ok ? null : t('note_fill_missing'),
  };
}

/** The status line key for a rate schedule job. Waiting while there is signal is waiting for the cloud (a busy or slow
 * model), not for signal; "Waiting for a connection." is only for no signal. */
export function rateJobLineKey(status: string, online: boolean): string {
  if (status === 'running') return 'common.reading';
  if (status === 'waiting' || status === 'waiting_quota') return online ? 'rates_waiting_cloud' : 'rates_queued';
  return 'rate_failed';
}
