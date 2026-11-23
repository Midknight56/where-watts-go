/// <reference types="node" />
import { execFileSync, spawnSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, symlinkSync, unlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterAll, beforeAll, expect, it } from 'vitest';

const shell = fileURLToPath(new URL('../../../', import.meta.url));
const copper = {
  background: '#F7F5F0', surface: '#FFFFFF', raised: '#E8E6E0', text: '#1E2422',
  second_text: '#414743', second_on_raised: '#414743', line: '#202722',
  main: '#C0622B', main_text: '#000000', device: '#1C8C5E', device_text: '#000000',
  cloud: '#DAE8EF', cloud_text: '#1E2422', wait: '#FAE6B9', wait_text: '#1E2422',
  error: '#792921', error_on_raised: '#792921', accent: '#C0622B', focus: '#33352B', shade: '#000000',
};
const theme = (light = copper) => ({ default: 'Copper wire', palettes: { 'Copper wire': { light } } });
const vite = join(shell, 'web/node_modules/vite/bin/vite.js');
let copy: string;
let dependencies: string;
let linked = false;

beforeAll(() => {
  copy = mkdtempSync(join(realpathSync(tmpdir()), 'app-theme-'));
  mkdirSync(join(copy, 'web'));
  for (const path of ['shared', 'tools/theme.mjs', 'firebase/remoteconfig.template.json', 'PRIVACY.md', 'web/src', 'web/kit', 'web/public', 'web/index.html',
    'web/package.json', 'web/vite.config.ts', 'web/privacy-page.mjs', 'web/tsconfig.json']) {
    mkdirSync(join(copy, path, '..'), { recursive: true });
    cpSync(join(shell, path), join(copy, path), { recursive: true });
  }
  dependencies = join(copy, 'web/node_modules');
  symlinkSync(join(shell, 'web/node_modules'), dependencies, 'junction');
  linked = true;
  writeFileSync(join(copy, 'shared/tables/theme.json'), JSON.stringify(theme()));
});

afterAll(() => {
  if (linked) unlinkSync(dependencies);
  if (copy) rmSync(copy, { recursive: true, force: true });
});

function builtCss(output: string) {
  mkdirSync(join(copy, 'web', output));
  execFileSync(process.execPath, [vite, 'build', '--configLoader', 'runner', '--mode', 'e2e', '--outDir', output], {
    cwd: join(copy, 'web'), encoding: 'utf8', windowsHide: true,
  });
  const assets = join(copy, 'web', output, 'assets');
  return readdirSync(assets).filter(name => name.endsWith('.css'))
    .map(name => readFileSync(join(assets, name), 'utf8')).join('\n');
}

function withTheme(data: object | null, check: () => void) {
  const path = join(copy, 'shared/tables/theme.json');
  if (data) writeFileSync(path, JSON.stringify(data));
  else unlinkSync(path);
  try {
    check();
  } finally {
    writeFileSync(path, JSON.stringify(theme()));
  }
}

function androidTheme(output: string) {
  return spawnSync(process.execPath, [join(copy, 'tools/theme.mjs'), '--android',
    join(copy, output, 'kotlin'), join(copy, output, 'res')], {
    encoding: 'utf8', windowsHide: true,
  });
}

it('builds web CSS from the copied app theme', () => {
  const css = builtCss('dist-copper');
  for (const [role, value] of Object.entries({ bg: copper.background, text: copper.text, main: copper.main, device: copper.device })) {
    expect(css.match(new RegExp(`--${role}:\\s*(#[a-f0-9]+)\\b`, 'i'))?.[1]?.toUpperCase(), role).toBe(value);
  }
  expect(css).not.toContain('prefers-color-scheme:dark');
});

it('generates the Android palette and window background from the copied app theme', () => {
  const result = androidTheme('generated-copper');
  expect(result.status, result.stderr).toBe(0);
  const kotlin = readFileSync(join(copy, 'generated-copper/kotlin/GeneratedTheme.kt'), 'utf8');
  expect(kotlin).toContain('"Copper wire"');
  for (const [role, value] of Object.entries({ background: copper.background, text: copper.text, main: copper.main, deviceChip: copper.device })) {
    expect(kotlin).toContain(`${role} = Color(0xFF${value.slice(1)})`);
  }
  expect(readFileSync(join(copy, 'generated-copper/res/values/theme-colors.xml'), 'utf8')).toContain(copper.background);
});

it('rejects grey text on white and names the pair', () => {
  withTheme(theme({ ...copper, background: '#FFFFFF', text: '#999999' }), () => {
    const result = androidTheme('generated-invalid');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: text on background.*4\.5:1/);
    expect(() => builtCss('dist-invalid')).toThrow(/Copper wire light: text on background.*4\.5:1/);
  });
});

it('rejects an accent below 3:1 on the background', () => {
  withTheme(theme({ ...copper, accent: copper.background }), () => {
    const result = androidTheme('generated-low-accent');
    expect(result.status).not.toBe(0);
    expect(result.stderr).toMatch(/Copper wire light: accent on background.*3:1/);
  });
});

it('uses the shell palette when the app theme is missing', () => {
  withTheme(null, () => {
    const shellTheme = JSON.parse(readFileSync(join(copy, 'web/kit/shell-theme.json'), 'utf8'));
    const expected = shellTheme.palettes[shellTheme.default].light;
    expect(builtCss('dist-fallback').match(/--bg:\s*(#[a-f0-9]+)/i)?.[1]?.toUpperCase()).toBe(expected.background);
    const result = androidTheme('generated-fallback');
    expect(result.status, result.stderr).toBe(0);
    expect(readFileSync(join(copy, 'generated-fallback/kotlin/GeneratedTheme.kt'), 'utf8')).toContain(`main = Color(0xFF${expected.main.slice(1)})`);
  });
});

it('builds the optional dark palette and night window background', () => {
  const dark = {
    ...copper, background: '#151E1B', surface: '#1F2A25', raised: '#29342F', text: '#F7F5F0',
    second_text: '#E8E6E0', second_on_raised: '#E8E6E0', line: '#F7F5F0',
    device: '#153D32', device_text: '#E8E6E0', cloud: '#1E3346', cloud_text: '#E8E6E0',
    wait: '#49351D', wait_text: '#E8E6E0', error: '#F8ABA2', error_on_raised: '#F8ABA2', focus: '#F7F5F0',
  };
  withTheme({ default: 'Copper wire', palettes: { 'Copper wire': { light: copper, dark } } }, () => {
    const css = builtCss('dist-dark');
    expect(css).toMatch(/prefers-color-scheme:\s*dark/i);
    expect(css).toMatch(/--bg:\s*#151e1b/i);
    const result = androidTheme('generated-dark');
    expect(result.status, result.stderr).toBe(0);
    expect(readFileSync(join(copy, 'generated-dark/kotlin/GeneratedTheme.kt'), 'utf8')).toContain('background = Color(0xFF151E1B)');
    expect(readFileSync(join(copy, 'generated-dark/res/values-night/theme-colors.xml'), 'utf8')).toContain(dark.background);
  });
});
