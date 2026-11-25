import type { GateState, Router, RunOptions } from '@kit';
import { checkLabel, cloudLabelTextBody, type LabelAnswer } from '@shared/logic/labelCheck';
import { typicalCard } from '@shared/logic/typical';
import prompt from '@shared/prompts/f2_label.txt?raw';
import { sourceSide } from '../ai/jobNote';
import { t } from '../app/strings';

export async function readLabel(router: Router, text: string, options?: RunOptions) {
  // Chrome's model sometimes quotes words without the number ("A/C rated input", 25 Nov 2026), which the check
  // refuses. Such an answer is asked for once more; if it is still so, the values that did pass are kept.
  let refusedAnswer: LabelAnswer | null = null;
  const answer = await router.runChecked<LabelAnswer>('f2_label', {
    prompt: prompt.replace('{text}', () => cloudLabelTextBody({ text }).text),
  }, {
    opts: options,
    check: value => {
      if (!checkLabel(text, value).refused.length) return { ok: true };
      refusedAnswer = value;
      return { ok: false, reason: 'quote', rule: 'each quote is the exact words from the label that hold its number' };
    },
  });
  const given = answer.ok ? answer.value ?? null : refusedAnswer;
  const { facts, refused, flag } = checkLabel(text, given ?? { watts: null, volts: null, amps: null, kwh_per_year: null });
  const side = given ? sourceSide(answer) : ('unknown' as const);
  return { facts, refused, flag: flag ? t('check_label') : null, side };
}

export function labelOptions(gate: Pick<GateState, 'kind'>, cloudPhoto: boolean) {
  return [...(gate.kind === 'available' || cloudPhoto ? ['photo'] : []), 'type', 'typical'];
}

export function typicalSummary(id: string) {
  const row = typicalCard(id);
  return row ? { ...row, source: t('source_typical'), sourceLine: row.source } : null;
}
