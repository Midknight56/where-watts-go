import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Shared role names mapped to the existing web and Android names.
const roles = {
  background: ['bg', 'background'],
  surface: ['surface', 'surface'],
  raised: ['raised', 'raised'],
  text: ['text', 'text'],
  second_text: ['text2', 'secondText'],
  second_on_raised: ['second-on-raised', 'secondOnRaised'],
  line: ['line', 'line'],
  main: ['main', 'main'],
  main_text: ['main-text', 'mainText'],
  device: ['device', 'deviceChip'],
  device_text: ['device-text', 'deviceChipText'],
  cloud: ['cloud', 'cloudChip'],
  cloud_text: ['cloud-text', 'cloudChipText'],
  wait: ['wait', 'waiting'],
  wait_text: ['wait-text', 'waitingText'],
  error: ['error', 'error'],
  error_on_raised: ['error-on-raised', 'errorOnRaised'],
  accent: ['accent', 'accent'],
  focus: ['focus', 'focus'],
  shade: ['shade', 'shade'],
};

const surfaces = ['background', 'surface', 'raised'];
const textPairs = {
  text: surfaces,
  second_text: surfaces,
  second_on_raised: ['raised'],
  main_text: ['main'],
  device_text: ['device'],
  cloud_text: ['cloud'],
  wait_text: ['wait'],
  error: surfaces,
  error_on_raised: ['raised'],
  background: ['error'],
  surface: ['error'],
};
const uiPairs = {
  accent: ['background'],
  line: [...surfaces, 'device', 'cloud', 'wait'],
  focus: [...surfaces, 'wait'],
};

const themeFile = new URL('../shared/tables/theme.json', import.meta.url);
const fallbackFile = new URL('../web/kit/shell-theme.json', import.meta.url);

function luminance(hex) {
  const linear = hex.slice(1).match(/../g).map((part) => {
    const channel = parseInt(part, 16) / 255;
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function contrast(a, b) {
  const values = [luminance(a), luminance(b)];
  return (Math.max(...values) + 0.05) / (Math.min(...values) + 0.05);
}

function validatePalette(label, colors) {
  for (const role of Object.keys(roles)) {
    if (typeof colors?.[role] !== 'string' || !/^#[\da-f]{6}$/i.test(colors[role])) {
      throw new Error(`${label}: ${role} needs a #RRGGBB colour`);
    }
  }
  const faults = [];
  for (const [minimum, pairs] of [[4.5, textPairs], [3, uiPairs]]) {
    for (const [foreground, backgrounds] of Object.entries(pairs)) {
      for (const background of backgrounds) {
        const ratio = contrast(colors[foreground], colors[background]);
        if (ratio < minimum) {
          faults.push(`${label}: ${foreground} on ${background} is ${ratio.toFixed(2)}:1, needs ${minimum}:1`);
        }
      }
    }
  }
  if (faults.length) throw new Error(faults.join('\n'));
}

export function loadTheme() {
  let source;
  try {
    source = readFileSync(themeFile, 'utf8');
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    source = readFileSync(fallbackFile, 'utf8');
  }
  const { default: name, palettes } = JSON.parse(source);
  if (typeof name !== 'string' || !name.trim() || !palettes || !Object.hasOwn(palettes, name)) {
    throw new Error('theme.json: default must name a palette');
  }
  for (const [label, palette] of Object.entries(palettes)) {
    validatePalette(`${label} light`, palette?.light);
    if (palette?.dark !== undefined) validatePalette(`${label} dark`, palette.dark);
  }
  return { name, ...palettes[name] };
}

export function themeCss({ light, dark }) {
  const css = (mode, colors) => `:root { color-scheme: ${mode};\n${Object.entries(roles)
    .map(([role, [name]]) => `  --${name}: ${colors[role]};`).join('\n')}\n}`;
  const lightCss = css('light', light);
  return dark ? `${lightCss}\n@media (prefers-color-scheme: dark) { ${css('dark', dark)} }` : lightCss;
}

export function themePlugin() {
  const id = 'virtual:app-theme.css';
  const resolved = `\0${id}`;
  return {
    name: 'app-theme',
    resolveId(source) { if (source === id) return resolved; },
    load(source) {
      if (source !== resolved) return;
      this.addWatchFile(fileURLToPath(themeFile));
      this.addWatchFile(fileURLToPath(fallbackFile));
      return themeCss(loadTheme());
    },
    transformIndexHtml() {
      const { light, dark } = loadTheme();
      const meta = (colors, media) => ({ tag: 'meta', attrs: { name: 'theme-color', content: colors.text, ...media } });
      return dark ? [meta(light, { media: '(prefers-color-scheme: light)' }), meta(dark, { media: '(prefers-color-scheme: dark)' })] : [meta(light)];
    },
  };
}

function generateAndroid(kotlinDir, resDir, { name, light, dark }) {
  const escapedName = name.replace(/[\u0000-\u001f\u007f-\u009f"\\$]/g,
    (char) => `\\u${char.charCodeAt(0).toString(16).padStart(4, '0')}`);
  const palette = (colors, isDark) => `Palette(\n        name = "${escapedName}",\n        dark = ${isDark},\n${Object.entries(roles)
    .map(([role, [, field]]) => `        ${field} = Color(0xFF${colors[role].slice(1).toUpperCase()}),`).join('\n')}\n    )`;
  const kotlin = `// Generated from theme.json.\npackage com.midknightltd.wherewattsgo.ui\n\nimport androidx.compose.ui.graphics.Color\n\ninternal object GeneratedTheme {\n    val light = ${palette(light, false)}\n    val dark: Palette? = ${dark ? palette(dark, true) : 'null'}\n}\n`;
  const write = (directory, file, data) => {
    mkdirSync(directory, { recursive: true });
    writeFileSync(join(directory, file), data);
  };
  const resources = (colors) => `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="bg">${colors.background}</color>\n    <bool name="theme_dark_system_icons">${luminance(colors.background) >= Math.sqrt(1.05 * 0.05) - 0.05}</bool>\n</resources>\n`;
  write(kotlinDir, 'GeneratedTheme.kt', kotlin);
  write(join(resDir, 'values'), 'theme-colors.xml', resources(light));
  // Overwrite any prior night resources when the app removes its dark palette.
  write(join(resDir, 'values-night'), 'theme-colors.xml', resources(dark ?? light));
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const [flag, kotlinDir, resDir] = process.argv.slice(2);
    if (flag !== '--android' || !kotlinDir || !resDir) throw new Error('Usage: node tools/theme.mjs --android <kotlin-dir> <res-dir>');
    generateAndroid(kotlinDir, resDir, loadTheme());
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
