/// <reference types="node" />
// Chips (boards of 24 Nov 2026): a chip with a fill draws no edge; a chip with no fill of its own (the surface it sits
// on, as Signed First's "Saved" and Chalk Ticket's "To read") draws a 2 pt line edge, which theme.mjs checks at 3:1
// on every surface. An app makes its status chips edged with --chip-plain-bg and --chip-plain-edge.
import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';

const css = readFileSync(new URL('../../src/ui/tokens.css', import.meta.url), 'utf8');
const escape = (text: string) => text.split('').map((c) => (/[\w-]/.test(c) ? c : '\\' + c)).join('');
const rule = (selector: string) => css.match(new RegExp('^' + escape(selector) + ' \\{([^}]*)\\}', 'm'))?.[1] ?? '';

it('a filled chip has no edge', () => {
  expect(rule('.chip')).not.toMatch(/box-shadow|border:\s*[1-9]/);
  for (const k of ['device', 'cloud', 'wait']) expect(rule(`.chip.${k}`)).not.toMatch(/box-shadow/);
});

it('an edged chip has the surface fill and a 2 pt line edge', () => {
  expect(rule('.chip.edge')).toMatch(/background:\s*var\(--surface\)/);
  expect(rule('.chip.edge')).toMatch(/box-shadow:\s*inset 0 0 0 2px var\(--line\)/);
});

it('the plain status chip can be made edged by the app', () => {
  expect(rule('.chip.plain')).toMatch(/background:\s*var\(--chip-plain-bg, var\(--raised\)\)/);
  expect(rule('.chip.plain')).toMatch(/box-shadow:\s*inset 0 0 0 var\(--chip-plain-edge, 0px\) var\(--line\)/);
});
