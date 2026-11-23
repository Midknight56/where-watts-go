import type { GateState, Router, RunOptions } from '@kit';
import { checkLabel, cloudLabelTextBody, type LabelAnswer } from '@shared/logic/labelCheck';
import { typicalCard } from '@shared/logic/typical';
import prompt from '@shared/prompts/f2_label.txt?raw';
import { sourceSide } from '../ai/jobNote';
import { t } from '../app/strings';

export async function readLabel(router: Router, text: string, options?: RunOptions) {
  const answer = await router.runChecked<LabelAnswer>('f2_label', {
    prompt: prompt.replace('{text}', () => cloudLabelTextBody({ text }).text),
  }, { opts: options });
  const { facts, refused, flag } = checkLabel(text, answer.ok && answer.value
    ? answer.value : { watts: null, volts: null, amps: null, kwh_per_year: null });
  return { facts, refused, flag: flag ? t('check_label') : null, side: answer.ok ? sourceSide(answer) : 'unknown' as const };
}

export function labelOptions(gate: Pick<GateState, 'kind'>, cloudPhoto: boolean) {
  return [...(gate.kind === 'available' || cloudPhoto ? ['photo'] : []), 'type', 'typical'];
}

export function typicalSummary(id: string) {
  const row = typicalCard(id);
  return row ? { ...row, source: t('source_typical'), sourceLine: row.source } : null;
}
