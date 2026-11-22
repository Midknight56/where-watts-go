import { describe, expect, it } from 'vitest';
import strings from '../tables/strings.domain.en.json';
import { formatBillDate, formatBillPeriod, formatDateRange, formatDay, formatReadingsTable, formatTime, formatTimeRange } from './display';

describe('display forms for dates and times (no dashes, no ISO dates on screen)', () => {
  it('shows a day as month and day', () => {
    expect(formatDay('2026-11-09')).toBe('Nov 9');
  });

  it('shows a pay period as "Nov 2 to Nov 15"', () => {
    expect(formatDateRange('2026-11-02', '2026-11-15')).toBe('Nov 2 to Nov 15');
  });

  it('adds the years only when a range crosses a year', () => {
    expect(formatDateRange('2026-12-28', '2027-01-10')).toBe('Dec 28, 2026 to Jan 10, 2027');
  });

  it('shows one day once', () => {
    expect(formatDateRange('2026-11-09', '2026-11-09')).toBe('Nov 9');
  });

  it('shows a shift as "9:00 AM to 5:30 PM" in the time written on the shift', () => {
    expect(formatTimeRange('2026-11-09T09:00:00-05:00', '2026-11-09T17:30:00-05:00')).toBe('9:00 AM to 5:30 PM');
  });

  it('keeps noon, midnight and a shift past midnight readable', () => {
    expect(formatTime('2026-11-09T12:00:00-05:00')).toBe('12:00 PM');
    expect(formatTime('2026-11-10T00:15:00-05:00')).toBe('12:15 AM');
    expect(formatTimeRange('2026-11-09T22:00:00-05:00', '2026-11-10T06:00:00-05:00')).toBe('10:00 PM to 6:00 AM');
  });

  it('uses the offset on the stamp across a clock change night', () => {
    expect(formatTime('2026-11-01T01:30:00-04:00')).toBe('1:30 AM');
    expect(formatTime('2026-11-01T01:30:00-05:00')).toBe('1:30 AM');
  });

  it('never prints a dash or a raw ISO date', () => {
    const shown = [formatDateRange('2026-11-02', '2026-11-15'), formatTimeRange('2026-11-09T09:00:00-05:00', '2026-11-09T17:30:00-05:00'),];
    for (const line of shown) {
      expect(line).not.toMatch(/\d{4}-\d{2}-\d{2}|[‐-―-]/);
      expect(line).not.toMatch(/[  ]/);
    }
  });

  it('has the workspace name hint for the shell', () => {
    expect(strings.workspace_name_hint).toBe('Home');
  });
});

describe('dates in the note to the provider and on bills and meter rows', () => {
  it('writes the bill period as "Oct 1 to Oct 31"', () => {
    expect(formatBillPeriod({ period_start: '2026-10-01', period_end: '2026-10-31' })).toBe('Oct 1 to Oct 31');
  });

  it('writes the bill date (its end date) with its year, "Oct 31, 2026"', () => {
    expect(formatBillDate({ period_end: '2026-10-31' })).toBe('Oct 31, 2026');
  });

  it('writes meter readings one per line as "Oct 1 · 500"', () => {
    expect(formatReadingsTable([{ at: '2026-10-01T08:00:00Z', value: 500 }, { at: '2026-10-31', value: 900.5 }]))
      .toBe('Oct 1 · 500\nOct 31 · 900.5');
  });
});

describe('reading years follow the period rule', () => {
  it('adds the year to every line when the readings cross a year', () => {
    expect(formatReadingsTable([{ at: '2025-12-28', value: 480 }, { at: '2026-01-27', value: 900 }], '2026-01-27'))
      .toBe('Dec 28, 2025 · 480\nJan 27, 2026 · 900');
  });

  it('adds the year when the readings are all in a year the bill date is not', () => {
    expect(formatReadingsTable([{ at: '2025-11-01', value: 400 }, { at: '2025-12-01', value: 450 }], '2026-01-05'))
      .toBe('Nov 1, 2025 · 400\nDec 1, 2025 · 450');
  });

  it('keeps short lines when every reading is in the bill date year', () => {
    expect(formatReadingsTable([{ at: '2026-10-01', value: 500 }, { at: '2026-10-31', value: 900 }], '2026-10-31'))
      .toBe('Oct 1 · 500\nOct 31 · 900');
  });
});
