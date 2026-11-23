import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import currencies from './tables/currencies.json';

const read = (path: string) => readFileSync(new URL('../' + path, import.meta.url), 'utf8');

describe('currencies come from one shared list', () => {
  it('lists 3 letter codes once each, USD first', () => {
    expect(currencies.listed.length).toBeGreaterThan(0);
    expect(currencies.listed.every((code) => /^[A-Z]{3}$/.test(code))).toBe(true);
    expect(new Set(currencies.listed).size).toBe(currencies.listed.length);
    expect(currencies.listed[0]).toBe('USD');
  });

  it('web, Android and iOS setup read shared/tables/currencies.json and keep no list of their own', () => {
    const web = read('web/src/screens/S02Setup.tsx');
    const android = read('android/app/src/main/java/com/midknightltd/wherewattsgo/ui/ScreensSetup.kt');
    const ios = read('ios/WhereWattsGo/Domain/Data/WattsRules.swift');
    for (const code of [web, android, ios]) expect(code).toContain('tables/currencies.json');
    expect(web).not.toMatch(/\[\s*'USD'\s*,/);
    expect(android).not.toContain('getAvailableCurrencies');
  });
});
