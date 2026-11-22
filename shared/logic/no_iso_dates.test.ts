import { readdirSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import strings from '../tables/strings.domain.en.json';
import notes from '../fixtures/ai/f8_note.json';
import { formatBillDate, formatReadingsTable } from './display';
import { builtinNote, fillNote } from './slots';

const iso = /\d{4}-\d{2}-\d{2}/;
const prompts = readdirSync(new URL('../prompts/', import.meta.url)).filter(name => name.endsWith('.txt'));

describe('no ISO date on a screen or in a note', () => {
  it.each(Object.entries(strings))('string %s has no ISO date', (_key, value) => {
    expect(value).not.toMatch(iso);
  });

  it.each(prompts)('prompt %s has no ISO date', name => {
    expect(readFileSync(new URL(`../prompts/${name}`, import.meta.url), 'utf8')).not.toMatch(iso);
  });

  it.each(notes.cases)('note fixture "$name" fills and expects no ISO date', ({ values, expect: want }) => {
    for (const value of Object.values(values)) expect(value).not.toMatch(iso);
    expect(JSON.stringify(want)).not.toMatch(iso);
  });

  it.each(['estimated', 'readings_differ'] as const)('the built in %s note shows formatted dates', kind => {
    const note = fillNote(builtinNote(kind), {
      NAME: 'SAMPLE CUSTOMER', ACCOUNT: 'DUMMY ACCOUNT', BILL_DATE: formatBillDate({ period_end: '2026-10-31' }),
      READINGS_TABLE: formatReadingsTable([{ at: '2026-10-01', value: 500 }, { at: '2026-10-31', value: 900 }]),
    });
    expect(note.ok).toBe(true);
    if (!note.ok) return;
    expect(note.subject + note.body).not.toMatch(iso);
    expect(note.body).toContain('dated Oct 31, 2026');
    expect(note.body).toContain('Oct 1 · 500\nOct 31 · 900');
  });
});
