import { useEffect, useState } from 'preact/hooks';
import { plainName, plainText } from '../ai/modelWords';
import { answerJson, createCloudQueue, HybridError, type Attachment, type CheckedResult, type JobHandler, type CallInput, type PayloadDescription, type PreviewDecision, type Router, type RunOptions } from '@kit';
import { canRemember } from '../ai/consent';
import { checkLabelText } from '@shared/logic/labelCheck';
import { checkBill, type BillAnswer } from '@shared/logic/billCheck';
import { checkMeter, type MeterPhotoAnswer } from '@shared/logic/meterCheck';
import { allDayHours, cloudHoursBody, deviceHoursGuesses, matchHours, nightGuesses, uniqueHours, unreadThings, type HoursItem } from '@shared/logic/hoursMatch';
import { checkRateCards, cloudRateBody } from '@shared/logic/rateCheck';
import { cloudCutsBody, cloudNoteBody, type CutText, type NoteCase, type NoteText } from '@shared/logic/slots';
import { selectCutTip, checkNoteRequest } from '@shared/logic/writing';
import { personalHit } from '@shared/logic/personalScan';
import { cardId } from '@shared/logic/cardId';
import type { Reading } from '@shared/logic/watts';
import f1 from '@shared/prompts/f1_label_photo.txt?raw';
import f3 from '@shared/prompts/f3_hours.txt?raw';
import f4 from '@shared/prompts/f4_bill.txt?raw';
import f5 from '@shared/prompts/f5_meter.txt?raw';
import f5Device from '@shared/prompts/f5_meter_device.txt?raw';
import meterPhoto from '@shared/rules/meter-photo.json';
import f6 from '@shared/prompts/f6_rates.txt?raw';
import f7 from '@shared/prompts/f7_cuts.txt?raw';
import f8 from '@shared/prompts/f8_note.txt?raw';
import { app, askUp, cloudOpen, type AppState } from '../app/core';
import { sourceSide } from '../ai/jobNote';
import { billDateValue, omittedFields, omittedHours, readHoursWithSource } from '../ai/deviceAnswerReaders';
import { createKvJobStore, queuePolicy } from '../ai/hybrid';
import { schemaGuard } from '../data/schemas';
import type { OwnerStore } from '../data/ownerStore';
import type { RateCard } from '../data/repo';
import { t } from '../app/strings';

const fill = (prompt: string, values: Record<string, string>) =>
  prompt.trim().replace(/(?<!\{)\{(\w+)\}(?!\})/g, (slot, key: string) => values[key] ?? slot);

export async function textOptions(text: string): Promise<RunOptions> {
  const repo = app.repo;
  const bills = await Promise.all(repo.snap().bills.map(bill => repo.billDetails(bill.id)));
  const deny = bills.flatMap(row => [row?.account_number, row?.customer_name, row?.service_address])
    .filter((value): value is string => typeof value === 'string');
  return cloudOpen() && repo === app.repo && !personalHit(text, deny) ? {} : { mode: 'ONLY_ON_DEVICE' };
}

// Use the read's own privacy check to decide whether the missing-model card is needed.
export function useTextReadUnavailable(text: string, { gate, online }: Pick<AppState, 'gate' | 'online'>) {
  const { repo } = app;
  const { bills } = repo.snap();
  const cloud = online && cloudOpen();
  const missing = gate.kind !== 'available';
  const [blocked, setBlocked] = useState<string | null>(null);
  useEffect(() => {
    let active = true;
    if (missing && cloud && text) {
      void textOptions(text).then(opts => {
        if (active) setBlocked(opts.mode === 'ONLY_ON_DEVICE' ? text : null);
      }).catch(() => {
        if (active) setBlocked(text);
      });
    } else setBlocked(null);
    return () => { active = false; };
  }, [text, missing, cloud, repo, bills]);
  return missing && (!cloud || blocked === text);
}

async function publicSchedule(text: string, name: string) {
  const repo = app.repo;
  const details = await Promise.all(repo.snap().bills.map(bill => repo.billDetails(bill.id)));
  const deny = details.flatMap(row => [row?.account_number, row?.customer_name, row?.service_address])
    .filter((value): value is string => typeof value === 'string');
  return repo === app.repo && !personalHit(text + '\n' + name, deny);
}

export async function filePhoto(file: File): Promise<Attachment> {
  const base64 = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(',')[1] ?? '');
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(file);
  });
  return { base64, mimeType: file.type, bytes: file.size };
}

export function photoUrl(image: Attachment) {
  return 'data:' + image.mimeType + ';base64,' + image.base64;
}

export function isIOS() {
  return /iPhone|iPad|iPod/.test(navigator.userAgent) || navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1;
}

// These keys are optional in the shell template. The app's own defaults keep the fallback paths usable.
export function thingsLimit() {
  try {
    const limit = app.hybrid.config.number('things_max');
    if (Number.isInteger(limit) && limit > 0) return limit;
  } catch { /* This shell does not declare the key yet. */ }
  return 60;
}

export function iphonePhotoEnabled() {
  try { return app.hybrid.config.bool('iphone_photo_cloud'); }
  catch { return true; }
}

export function deviceImageReady() {
  return app.hybrid.gate.check(['text', 'image']).then(state => state.kind === 'available');
}

export function photoConsent(image: Attachment) {
  const owner = app.store;
  return async (desc: PayloadDescription): Promise<PreviewDecision> => {
    if (app.store !== owner || !cloudOpen()) return 'not_now';
    const url = photoUrl(image);
    const preview = new Image();
    preview.src = url;
    try { await preview.decode(); } catch { return 'not_now'; }
    if (app.store !== owner || !cloudOpen()) return 'not_now';
    const decision = await askUp(desc, { url, width: preview.naturalWidth, height: preview.naturalHeight });
    return app.store === owner && cloudOpen() ? decision : 'not_now';
  };
}

export type AnswerSide = ReturnType<typeof sourceSide>;
type OnSide = (side: AnswerSide) => void;
type OnTimeout = (message: string) => void;

function reportDeviceTimeout(answer: CheckedResult, onTimeout?: OnTimeout) {
  if (!answer.ok && answer.reason === 'timeout' && answer.source === 'device') onTimeout?.(t('device_read_timeout'));
}

interface PhotoOptions {
  onSide?: OnSide;
  cloud?: boolean;
  ask?: (desc: PayloadDescription) => Promise<PreviewDecision>;
}

async function photoRunOptions(router: Router, id: string, input: CallInput, mode: RunOptions['mode'], { cloud = true, ask }: PhotoOptions) {
  if (!cloud) return { mode: 'ONLY_ON_DEVICE' } satisfies RunOptions;
  const opts = { mode };
  if (!ask || !await router.willUseCloud(id, input, opts)) return ask ? { mode: 'ONLY_ON_DEVICE' } satisfies RunOptions : opts;
  const decision = await ask(router.describe(id, input, opts));
  if (decision !== 'send') return null;
  return { mode: 'ONLY_IN_CLOUD', consentGiven: true } satisfies RunOptions;
}

export async function readLabelPhoto(router: Router, image: Attachment, iphone: boolean, options: PhotoOptions = {}) {
  const input = { prompt: f1.trim(), attachments: [image] };
  const opts = await photoRunOptions(router, 'f1_label_text', input, iphone ? 'ONLY_IN_CLOUD' : 'PREFER_ON_DEVICE', options);
  if (!opts) return null;
  const answer = await router.runChecked<{ text: string }>('f1_label_text', input, { opts });
  const text = answer.ok && answer.value ? checkLabelText({ ...answer.value, text: plainText(answer.value.text) }, true) : null;
  if (text && answer.ok) options.onSide?.(sourceSide(answer));
  return text;
}

export async function readHours(router: Router, line: string, names: string[], opts: RunOptions, onTimeout?: OnTimeout) {
  const body = cloudHoursBody({ line, thing_names: names });
  const answer = await router.runChecked<{ items: HoursItem[] }>('f3_hours', {
    prompt: fill(f3, { line: body.line, thing_names: JSON.stringify(body.thing_names) }),
  }, { opts });
  reportDeviceTimeout(answer, onTimeout);
  let value = answer.ok ? answer.value : undefined;
  let leftOut = answer.ok ? answer.leftOut : undefined;
  if (answer.ok && answer.source === 'device' && leftOut?.length) {
    // Recheck the original rows in order, with the appliance name and source line available.
    const id = 'ai/f3_hours.schema.json';
    const raw = answerJson(answer.text, schemaGuard.modelSchema(id));
    const repaired = schemaGuard.salvageDeviceAnswer(id, raw, (path, text) =>
      readHoursWithSource(path, text, raw, body.line, body.thing_names));
    if (repaired.ok) {
      value = repaired.value as typeof value;
      leftOut = repaired.leftOut;
    }
  }
  const items = (value?.items ?? []).map(item => ({ ...item, thing_name: plainName(item.thing_name) }));
  const { unique, conflicts, refused } = uniqueHours(items, names);
  const said = answer.ok ? allDayHours(line, names, unique).filter(item => !conflicts.has(item.thing_name.toLowerCase())) : unique;
  const deviceGuesses = answer.ok && answer.source === 'device' ? deviceHoursGuesses(line, names, said) : [];
  const night = answer.ok ? nightGuesses(line, names, said) : [];
  const guessed = said.filter(item => night.includes(item) || deviceGuesses.includes(item));
  const checked = matchHours(said.filter(item => !guessed.includes(item)), names);
  const got = [...checked.matched, ...checked.pick];
  // The named things that got no hours are asked for on the screen.
  const unread = answer.ok ? unreadThings(line, names, got, conflicts) : [];
  checked.refused.push(...refused);
  // A refused guess that no row asks about still brings the line that says to set the hours.
  checked.refused.push(...guessed.filter(item => !unread.some(name => name.toLowerCase() === item.thing_name.toLowerCase())));
  for (const { thing_name } of deviceGuesses) {
    if (!unread.some(name => name.toLowerCase() === thing_name.toLowerCase())) unread.push(thing_name);
  }
  if (leftOut) {
    const omitted = omittedHours(leftOut, allDayHours(line, names, []));
    const missing = [...omitted.map(entry => entry.name || `#${entry.number}`),
      ...checked.refused.map(item => item.thing_name)];
    for (const name of missing) {
      if (name && !unread.some(asked => asked.toLowerCase() === name.toLowerCase())) unread.push(name);
    }
  }
  return { ...checked, unread, side: answer.ok ? sourceSide(answer) : null };
}

export async function readBill(router: Router, text: string, photo?: Attachment) {
  const answer = await router.runChecked<BillAnswer>('f4_bill', {
    prompt: fill(f4, { text }), ...(photo ? { attachments: [photo] } : {}),
  });
  if (!answer.ok || !answer.value) return null;
  // The photo stays visible for confirmation against the original. Pasted text is checked directly.
  // A photo's quotes are the model's own words, shown for review; a pasted bill's quotes must match its text as sent.
  const value = photo ? Object.fromEntries(Object.entries(answer.value).map(([key, fact]) =>
    [key, fact ? { ...fact, quote: plainText(fact.quote) } : fact])) as unknown as BillAnswer : { ...answer.value };
  const shapeOmissions = omittedFields(answer.leftOut, value);
  if (!photo && answer.leftOut) {
    // A photo may use the recovered quote as evidence. A pasted bill must use the person's source.
    const original = answerJson(answer.text) as BillAnswer | undefined;
    for (const key of ['period_start', 'period_end'] as const) {
      const fact = value[key];
      const before = original?.[key]?.value;
      if (fact && typeof before === 'string' && before !== fact.value && billDateValue(before, text) !== fact.value) {
        value[key] = null;
        shapeOmissions.push(key);
      }
    }
  }
  const quotes = Object.values(value).flatMap(fact => fact ? [fact.quote] : []);
  const result = checkBill(photo ? quotes.join('\n') : text, value, answer.source === 'device');
  result.refused.push(...shapeOmissions);
  return { ...result, side: sourceSide(answer), shapeOmissions };
}

export async function readMeterPhoto(router: Router, image: Attachment, at: string, last: Reading | null, options: PhotoOptions = {}) {
  const input = { prompt: f5.trim(), attachments: [image] };
  const opts = await photoRunOptions(router, 'f5_meter', input, 'PREFER_ON_DEVICE', options);
  if (!opts) return null;
  const device = opts.mode === 'ONLY_ON_DEVICE' ||
    (opts.mode === 'PREFER_ON_DEVICE' && !await router.willUseCloud('f5_meter', input, opts));
  const answer = device
    ? await router.runChecked<MeterPhotoAnswer>('f5_meter_device', {
      ...input, prompt: fill(f5Device, { max_device_digits: String(meterPhoto.max_device_digits) }),
    })
    : await router.runChecked<MeterPhotoAnswer>('f5_meter', input, { opts });
  const result = answer.ok && answer.value ? checkMeter(answer.value, at, last, device || answer.source === 'device') : null;
  if (result?.ok && answer.ok) options.onSide?.(sourceSide(answer));
  return result;
}

export function rateInput(schedule: string) {
  return { prompt: fill(f6, cloudRateBody({ schedule })) };
}

export async function readRates(router: Router, schedule: string, opts: RunOptions) {
  const answer = await router.runChecked<{ cards: { topic: string; quote: string }[] }>('f6_rates', rateInput(schedule), { opts });
  return answer.ok ? { cards: checkRateCards(schedule, answer.value?.cards ?? []), side: sourceSide(answer) } : { reason: answer.reason, failure: answer.failure };
}

export async function writeCuts(router: Router, names: string[], opts: RunOptions, onSide?: OnSide, onTimeout?: OnTimeout) {
  const body = cloudCutsBody({ thing_names: names });
  const prompt = fill(f7, { thing_names: JSON.stringify(body.thing_names) });
  const answer = await router.runChecked<{ cuts: CutText[] }>('f7_cuts', { prompt },
    { opts, check: ({ cuts }) => selectCutTip(cuts, names, opts.mode !== 'ONLY_IN_CLOUD')
    ? { ok: true } : { ok: false, reason: 'app_check' } });
  reportDeviceTimeout(answer, onTimeout);
  if (!answer.ok || !answer.value) return [];
  const cut = selectCutTip(answer.value.cuts, names, answer.source === 'device');
  if (cut) {
    onSide?.(sourceSide(answer));
    return [cut];
  }
  // The kit only exposes the answering side after the check. Keep the cloud's one retry when its first answer had extras.
  if (answer.source !== 'cloud' || answer.tries !== 1 || answer.value.cuts.length <= 1) return [];
  try {
    const retry = await router.run<{ cuts: CutText[] }>('f7_cuts', {
      prompt: 'Your last answer broke this rule: give exactly one tip for the first name.\n\n' + prompt,
    }, { ...opts, mode: 'ONLY_IN_CLOUD', consentGiven: true, modelIndex: answer.modelIndex ?? undefined });
    const retried = selectCutTip(retry.value?.cuts ?? [], names, false);
    if (!retried) return [];
    onSide?.(sourceSide(retry));
    return [retried];
  } catch {
    return [];
  }
}

export async function writeProviderNote(router: Router, kind: NoteCase, opts?: RunOptions, onSide?: OnSide, onTimeout?: OnTimeout) {
  const answer = await router.runChecked<NoteText>('f8_note', { prompt: fill(f8, cloudNoteBody({ kind })) },
    { opts, check: value => checkNoteRequest(value.body, kind) ? { ok: true } : { ok: false, reason: 'app_check' } });
  reportDeviceTimeout(answer, onTimeout);
  if (answer.ok && answer.value) onSide?.(sourceSide(answer));
  return answer.ok ? answer.value?.body ?? null : null;
}

// The schedule queue keeps its jobs and payloads in the work table under their own prefix: apart from the shell's
// queue (which lists every "job:" row of the work table), and out of the private table, whose values the send check
// holds (a queued schedule kept there held its own send).
const RATES = 'rates/';
const oldRateRow = (key: string) => key.startsWith('job:') || key.startsWith('job_payload_');

/** Moves schedule jobs saved in the private table by an older build to the work table, once. */
async function moveOldRateRows(owner: OwnerStore) {
  await owner.tx(['private', 'work'], async tx => {
    for (const key of await tx.keys('private')) {
      if (!oldRateRow(key)) continue;
      tx.put('work', RATES + key, await tx.get('private', key));
      tx.del('private', key);
    }
  });
}

function createRateQueue(owner: OwnerStore) {
  const repo = app.repo;
  const ready = moveOldRateRows(owner);
  const jobs = createKvJobStore(() => ({
    ...owner,
    get: (_, key) => owner.get('work', RATES + key),
    all: async () => (await owner.all('work')).filter(row => row.key.startsWith(RATES))
      .map(row => ({ ...row, key: row.key.slice(RATES.length) })) as never,
    tx: (_, run) => owner.tx(['work'], tx => run({
      get: (_, key) => tx.get('work', RATES + key),
      keys: async () => (await tx.keys('work')).filter(key => key.startsWith(RATES)).map(key => key.slice(RATES.length)),
      put: (_, key, value) => tx.put('work', RATES + key, value),
      del: (_, key) => tx.del('work', RATES + key),
    })),
  }));
  const readSchedule: JobHandler = async (job, { payload, modelIndex }) => {
    if (!payload || typeof payload !== 'object' || Array.isArray(payload) ||
      typeof payload.schedule !== 'string' || typeof payload.name !== 'string' || typeof payload.workspaceId !== 'string') {
      throw new HybridError('bad_request', 'invalid schedule');
    }
    const { schedule, name, workspaceId } = payload;
    if (owner !== app.store || repo.snap().workspace?.id !== workspaceId || !await publicSchedule(schedule, name)) {
      throw new HybridError('bad_request', 'schedule unavailable');
    }
    const result = await readRates(app.hybrid.router, schedule, { consentGiven: true, modelIndex, stepDown: false });
    if (!result.cards) throw new HybridError(result.failure ?? 'bad_output', result.reason);
    if (owner !== app.store) throw new HybridError('cloud_off', 'owner changed');
    const sourceName = name || t('rate_source');
    const cards = [...new Map(result.cards.map(card => {
      const id = cardId(sourceName, card.topic, card.quote);
      return [id, { ...card, id, source_name: sourceName } as RateCard];
    })).values()];
    await repo.putCards(cards, workspaceId);
    app.telemetry.log('rates_read', { outcome: cards.length ? 'cards' : 'empty', count: cards.length });
    return { count: cards.length, side: result.side, ids: cards.map(card => card.id) };
  };
  const queue = createCloudQueue({
    store: jobs,
    payloads: {
      get: key => owner.get('work', RATES + key),
      set: (key, value) => owner.put('work', RATES + key, value),
      delete: key => owner.del('work', RATES + key),
      keys: async () => (await owner.all('work')).filter(row => row.key.startsWith(RATES)).map(row => row.key.slice(RATES.length)),
    },
    deviceId: app.state.prefs.device_id,
    policy: queuePolicy(Number(app.hybrid.config.number('queue_min_gap_ms')) || 4000),
    handlers: { f6_rates: readSchedule },
    isCloudOn: () => owner === app.store && cloudOpen(),
    hasStandingYes: feature => canRemember(feature) && app.state.consent.text_features.includes(feature),
    signal: app.signal,
    modelCount: () => app.hybrid.config.modelList('cloud_models_heavy').length,
    refreshAuth: app.fb ? () => app.fb!.kit.refreshAuth() : undefined,
  });
  return { owner, queue, jobs, ready };
}

let rates: ReturnType<typeof createRateQueue> | undefined;

export function rateQueue() {
  if (!app.store || !app.hybrid) return undefined;
  if (rates?.owner !== app.store) {
    rates?.queue.stop();
    rates = createRateQueue(app.store);
  }
  return rates;
}

export async function resumeRates() {
  const rates = rateQueue();
  await rates?.ready;
  rates?.queue.start();
  await rates?.queue.tick();
}

export async function submitRates(schedule: string, name: string) {
  const rates = rateQueue();
  const workspaceId = app.repo.snap().workspace?.id;
  if (!rates || !workspaceId || !await publicSchedule(schedule, name)) return 'private';
  await rates.ready;
  const desc = app.hybrid.router.describe('f6_rates', rateInput(schedule));
  if (await askUp(desc) !== 'send' || app.store !== rates.owner || !cloudOpen()) return 'declined';
  await rates.queue.enqueue('f6_rates', 'f6_rates', { schedule, name, workspaceId },
    { approved: true, private: true, bytes: desc.bytes, sourceVersion: workspaceId });
  app.telemetry.log('rates_read', { outcome: 'queued', count: 0 });
  void resumeRates();
  return 'queued';
}
