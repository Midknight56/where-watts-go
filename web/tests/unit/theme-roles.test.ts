/// <reference types="node" />
// The redesign adds three optional colour roles: hair (row dividers), ok (done marks) and accent_text (orange words).
// A theme without them still builds: hair falls back to line, ok and accent_text to text.
import { expect, it } from 'vitest';
// @ts-expect-error plain JavaScript tool without types
import { themeCss, checkPalette } from '../../../tools/theme.mjs';
import { copper } from '../theme-fixture';

const one = (light: Record<string, string>) => themeCss({ light, series: { light: ['#006152', '#8B3472'], dark: ['#006152', '#8B3472'] } });

it('writes the new roles when the theme has them', () => {
  const css = one({ ...copper, hair: '#C5D3EA', ok: '#17754A', accent_text: '#B24A0E' });
  expect(css).toContain('--hair: #C5D3EA;');
  expect(css).toContain('--ok: #17754A;');
  expect(css).toContain('--accent-text: #B24A0E;');
});

it('falls back when the theme has none of them', () => {
  const css = one(copper);
  expect(css).toContain(`--hair: ${copper.line};`);
  expect(css).toContain(`--ok: ${copper.text};`);
  expect(css).toContain(`--accent-text: ${copper.text};`);
});

it('checks ok and accent_text as text on every surface', () => {
  expect(() => checkPalette('t', { ...copper, ok: '#FFFFFF' })).toThrow(/ok on background/);
  expect(() => checkPalette('t', { ...copper, accent_text: '#FFFFFF' })).toThrow(/accent_text on background/);
  expect(() => checkPalette('t', { ...copper, hair: 'blue' })).toThrow(/hair needs a #RRGGBB/);
  expect(() => checkPalette('t', { ...copper, hair: '#F0F0F0' })).not.toThrow();
});

it('does not need line on the chip colours: the redesigned chips have no outline', () => {
  // Count My Hours dark: line #6F9A96 on device #7FE0B0 is 1.96:1; the chip shows its state with an icon and a word.
  expect(() => checkPalette('t', { ...copper, device: '#3A4A44', device_text: '#FFFFFF', line: '#5E6B66' })).not.toThrow();
  expect(() => checkPalette('t', { ...copper, line: '#F0F0F0' })).toThrow(/line on background/);
});
