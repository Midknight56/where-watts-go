import { meterUse, type Reading } from './watts';

export function checkMeter(answer: { digits: string }, at: string, last: Reading | null) {
  if (!/^\d+$/.test(answer.digits)) return { ok: false, reason: 'digits' } as const;
  const value = Number(answer.digits);
  if (!Number.isSafeInteger(value)) return { ok: false, reason: 'value' } as const;
  const reading = { at, value };
  const check = meterUse(reading, last);
  return check.ok ? { ...check, reading } : check;
}

export function cloudMeterBody(input: { image: string }, consent: boolean) {
  return consent === true && input.image.trim() !== '' ? { image: input.image } : null;
}
