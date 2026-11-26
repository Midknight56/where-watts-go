import { meterUse, type Reading } from './watts';
import photo from '../rules/meter-photo.json';

export interface MeterPhotoAnswer {
  digits: string;
  unit?: string | null;
  meter_number?: string | null;
}

export function checkMeter(answer: MeterPhotoAnswer, at: string, last: Reading | null, device = false) {
  if ((device || answer.unit !== undefined) && !photo.units.includes(answer.unit?.trim().toLowerCase() ?? ''))
    return { ok: false, reason: 'unit' } as const;
  let wholeDigits = answer.digits;
  if (device) {
    if (!/^[0-9]+(?:\.[0-9]+)?$/.test(answer.digits)) return { ok: false, reason: 'digits' } as const;
    wholeDigits = answer.digits.split('.')[0];
    const readingDigits = wholeDigits.replace(/^0+/, '');
    const serialGroups = answer.meter_number?.match(/[0-9]+/g) ?? [];
    if (wholeDigits.length > photo.max_device_digits || serialGroups.some(group => group.replace(/^0+/, '') === readingDigits)) {
      return { ok: false, reason: 'digits' } as const;
    }
  } else if (!wholeDigits || /[^0-9]/.test(wholeDigits)) {
    return { ok: false, reason: 'digits' } as const;
  }
  const value = Number(wholeDigits);
  if (!Number.isSafeInteger(value)) return { ok: false, reason: 'value' } as const;
  const reading = { at, value };
  const check = meterUse(reading, last);
  return check.ok ? { ...check, reading } : check;
}

export function cloudMeterBody(input: { image: string }, consent: boolean) {
  return consent === true && input.image.trim() !== '' ? { image: input.image } : null;
}
