import { readFileSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import typical from '../rules/typical.json';
import strings from '../tables/strings.domain.en.json';
import { pickTypical, typicalCard, typicalHeader, typicalRows } from './typical';

const read = (path: string) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'));
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
ajv.addSchema(read('../schemas/domain_enums.json'));
ajv.addSchema(read('../schemas/thing.schema.json'));

describe('typical values (S04 picker)', () => {
  it('has sourced rows, each with its source, status, read date and exact quote', () => {
    expect(typical.rows.length).toBe(35);
    for (const row of typical.rows) {
      const source = (typical.sources as Record<string, { url: string; http_status: number; read_date: string }>)[row.source];
      expect(source, row.id).toBeDefined();
      expect(source.url).toMatch(/^https:\/\/www1?\.(eere\.)?energy\.gov\//);
      expect(source.http_status).toBe(200);
      expect(source.read_date).toBe('2026-11-22');
      expect(row.quote).toContain(String(row.watts));
      expect(row.duty_percent).toBeNull();
    }
  });

  it('keeps ids unique and watts inside the label range', () => {
    const ids = typical.rows.map(row => row.id);
    expect(new Set(ids).size).toBe(ids.length);
    for (const row of typical.rows) {
      expect(row.watts).toBeGreaterThanOrEqual(0.1);
      expect(row.watts).toBeLessThanOrEqual(20000);
    }
  });

  it('picks the microwave as the source prints it', () => {
    expect(pickTypical('microwave_oven')).toEqual({
      name: 'Microwave oven', watts: 1000, volts: null, amps: null, kwh_per_year: null,
      quotes: { watts: 'Microwave Oven 1000 5-30 5-30 $.50-$3.00' }, source: 'typical', hours_per_day: null,
      hours_per_month: { min: 5, max: 30 },
    });
  });

  it('gives the TV its hours a day from the 2022 survey', () => {
    expect(pickTypical('television')).toMatchObject({ watts: 81, hours_per_day: 5.8, source: 'typical',
      quotes: { watts: '81 W active mode; 5.8 hours/day per TV' }, hours_per_month: null });
  });

  it('keeps a decimal hours range exactly (toaster 1 to 3.5 hours a month)', () => {
    expect(pickTypical('toaster')?.hours_per_month).toEqual({ min: 1, max: 3.5 });
  });

  it('returns null for an id that is not in the table', () => {
    expect(pickTypical('jet_engine')).toBeNull();
  });

  it('lists the rows sorted by name for the picker', () => {
    const names = typicalRows().map(row => row.name);
    expect(names).toEqual([...names].sort((a, b) => a.localeCompare(b, 'en')));
    expect(names).toHaveLength(35);
  });

  it('makes a valid thing once the person adds hours, duty, side and time', () => {
    const pick = pickTypical('clothes_dryer');
    expect(pick).not.toBeNull();
    const { hours_per_month: _, ...fields } = pick!;
    const thing = {
      id: '0b7c2b8e-4c1a-4f3e-9a51-6f2d8c1e3a40', ...fields, hours_per_day: 1, duty_percent: 100,
      side: 'device', at: '2026-11-22T12:00:00.000Z',
    };
    const valid = ajv.validate('thing.schema.json', thing);
    expect(valid, ajv.errorsText()).toBe(true);
  });
});

describe('typical picker lines (S04): the source shows once', () => {
  it('gives each source a short name, with the real author for the TV figure', () => {
    expect(typical.sources.doe_nrel_lesson.short_name).toBe('the U.S. Department of Energy');
    expect(typical.sources.doe_tv_2022.short_name).toBe('Fraunhofer USA');
  });

  it('puts the main source in one top line', () => {
    expect(typicalHeader()).toBe('Typical values from the U.S. Department of Energy');
  });

  it('shows a DOE card with its monthly hours and no source line', () => {
    expect(typicalCard('microwave_oven')).toEqual({
      name: 'Microwave oven', watts: '1000 W', hours: '5 to 30 hours a month', source: null,
    });
  });

  it('shows the TV card with hours a day and its own source line', () => {
    expect(typicalCard('television')).toEqual({
      name: 'TV', watts: '81 W', hours: '5.8 hours a day', source: 'From Fraunhofer USA',
    });
  });

  it('labels the row that opens the full citation', () => {
    expect(typicalCard('jet_engine')).toBeNull();
    expect(strings.typical_source).toBe('Source');
  });
});
