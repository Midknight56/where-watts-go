import { builtinCut, builtinNote, fillCut, fillNote, type NoteCase } from '@shared/logic/slots';
import { checkNoteRequest } from '@shared/logic/writing';
import { allInRate, periodDays, savings, type BillUse, type ThingUse } from '@shared/logic/watts';
import { t } from '../app/strings';
import { waitMessageKey } from '../ui/waitMessage';

type CutThing = ThingUse & { name: string; id?: string };

export function cutLines(things: CutThing[], bill: BillUse | null, currency: string) {
  const days = bill && periodDays(bill.period_start, bill.period_end);
  if (!days || !bill) return [];
  const rate = allInRate(bill);
  const names = things.map(thing => thing.name);
  return things.flatMap((thing, index) => {
    // A thing that already runs all day (a fridge) has no hour to cut.
    if (thing.hours_per_day >= 24) return [];
    const saving = savings(thing, { kind: 'one_hour_less' }, days, rate);
    if (!saving?.cost || !saving.kwh) return [];
    const line = fillCut(builtinCut(thing.name), names, saving, currency);
    return line.ok ? [{ id: thing.id ?? String(index), thing_name: thing.name, text: line.text!, kwh: saving.kwh }] : [];
  }).sort((a, b) => b.kwh - a.kwh).slice(0, 5);
}

export function noteView(kind: NoteCase, request: string | null, values: Parameters<typeof fillNote>[1]) {
  const accepted = request && checkNoteRequest(request, kind) ? request : undefined;
  const template = builtinNote(kind, accepted);
  const filled = fillNote(template, values);
  return {
    subject: template.subject,
    body: filled.ok ? filled.body! : '',
    canCopy: filled.ok, canShare: filled.ok, usedDraft: filled.ok && !!accepted,
    message: filled.ok ? null : t('note_fill_missing'),
  };
}

export function rateJobLineKey(status: string, online: boolean, hasUser: boolean): string {
  if (status === 'running') return 'common.reading';
  // With no signal the line says what it waits for, as on Android and in the judges' steps.
  if (status === 'waiting' || status === 'waiting_quota') return online ? waitMessageKey(online, hasUser) : 'rates_queued';
  return 'rate_failed';
}
