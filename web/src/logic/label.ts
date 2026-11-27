import { answerJson, type GateState, type Router, type RunOptions } from '@kit';
import { checkLabel, cloudLabelTextBody, type LabelAnswer } from '@shared/logic/labelCheck';
import { typicalCard } from '@shared/logic/typical';
import prompt from '@shared/prompts/f2_label.txt?raw';
import { sourceSide } from '../ai/jobNote';
import { t } from '../app/strings';
import { omittedFields } from '../ai/deviceAnswerReaders';

function isBlank(value: unknown) {
  return value == null || (typeof value === 'string' && value.trim() === '');
}

function hasLabelContent(raw: unknown) {
  if (raw && typeof raw === 'object' && !Array.isArray(raw)) {
    const { value, quote } = raw as { value?: unknown; quote?: unknown };
    return !isBlank(value) || !isBlank(quote);
  }
  return !isBlank(raw);
}

export async function readLabel(router: Router, text: string, options?: RunOptions) {
  // Chrome's model sometimes quotes words without the number ("A/C rated input", 25 Nov 2026), which the check
  // refuses. Such an answer is asked for once more; if it is still so, the values that did pass are kept.
  const blank: LabelAnswer = { watts: null, volts: null, amps: null, kwh_per_year: null };
  let refusedAnswer: { value: LabelAnswer; omitted: Array<keyof LabelAnswer> } | null = null;
  const answer = await router.runChecked<LabelAnswer>('f2_label', {
    prompt: prompt.replace('{text}', () => cloudLabelTextBody({ text }).text),
  }, {
    opts: options,
    check: (value, raw) => {
      if (!checkLabel(text, value).refused.length) return { ok: true };
      const original = answerJson(raw) as Partial<LabelAnswer> | undefined;
      const omitted = (Object.keys(blank) as Array<keyof LabelAnswer>)
        .filter(key => value[key] === null && hasLabelContent(original?.[key]));
      refusedAnswer = { value, omitted };
      return { ok: false, reason: 'quote', rule: 'each quote is the exact words from the label that hold its number' };
    },
  });
  const fallback = refusedAnswer as { value: LabelAnswer; omitted: Array<keyof LabelAnswer> } | null;
  const given = answer.ok ? answer.value ?? null : fallback?.value;
  const { facts, refused, flag } = checkLabel(text, given ?? blank);
  const omitted = answer.ok
    ? omittedFields(answer.leftOut?.filter(({ raw }) => hasLabelContent(raw)), blank)
    : fallback?.omitted ?? [];
  refused.push(...omitted);
  const side = given ? sourceSide(answer) : ('unknown' as const);
  return { facts, refused, flag: flag ? t('check_label') : null, side };
}

export function labelReadMessage(result: Awaited<ReturnType<typeof readLabel>>, filled: boolean) {
  return result.flag ?? (result.refused.length ? t('label_value_refused') : filled ? null : t('no_model_label'));
}

export function labelOptions(gate: Pick<GateState, 'kind'>, cloudPhoto: boolean) {
  return [...(gate.kind === 'available' || cloudPhoto ? ['photo'] : []), 'type', 'typical'];
}

export function typicalSummary(id: string) {
  const row = typicalCard(id);
  return row ? { ...row, source: t('source_typical'), sourceLine: row.source } : null;
}
