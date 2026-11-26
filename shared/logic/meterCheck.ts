import { meterUse, type Reading } from './watts';
import photo from '../rules/meter-photo.json';

export interface MeterPhotoAnswer {
  digits: string;
  unit?: string;
  meter_number?: string;
}

export function checkMeter(answer: MeterPhotoAnswer, at: string, last: Reading | null, device = false) {
  if ((device || answer.unit !== undefined) && !photo.units.includes(answer.unit?.trim().toLowerCase() ?? ''))
    return { ok: false, reason: 'unit' } as const;
  if (!answer.digits || /[^0-9]/.test(answer.digits)) return { ok: false, reason: 'digits' } as const;
  if (device) {
    const number = answer.meter_number?.trim();
    if (answer.digits.length > photo.max_device_digits || number === undefined ||
        (number !== '' && number.replace(/^0+/, '') === answer.digits.replace(/^0+/, ''))) {
      return { ok: false, reason: 'digits' } as const;
    }
  }
  const value = Number(answer.digits);
  if (!Number.isSafeInteger(value)) return { ok: false, reason: 'value' } as const;
  const reading = { at, value };
  const check = meterUse(reading, last);
  return check.ok ? { ...check, reading } : check;
}

export function cloudMeterBody(input: { image: string }, consent: boolean) {
  return consent === true && input.image.trim() !== '' ? { image: input.image } : null;
}
