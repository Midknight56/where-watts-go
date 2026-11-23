// Takes a picture of every screen in layout.routes.json at a phone and a desktop size, into docs/screens/<size>/.
// Headless and muted. Needs the e2e build served: node tools/screens.mjs <base url>, for example
// cd web && npx vite preview --mode e2e --outDir dist-e2e --port 4195 --strictPort --host 127.0.0.1
import { mkdirSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(fileURLToPath(new URL('..', import.meta.url)));
const base = (process.argv[2] ?? '').replace(/\/$/, '');
if (!base) throw new Error('usage: node tools/screens.mjs <base url>');
const { chromium } = createRequire(join(root, 'web', 'package.json'))('@playwright/test');
const cfg = JSON.parse(readFileSync(join(root, 'layout.routes.json'), 'utf8'));
const sizes = [
  { name: 'phone', width: 360, height: 780, mobile: true, scale: 3 },
  { name: 'desktop', width: 1280, height: 800, mobile: false, scale: 1 },
];
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

const browser = await chromium.launch({ headless: true, args: ['--mute-audio'] });
let count = 0;
try {
  for (const size of sizes) {
    const dir = join(root, 'docs', 'screens', size.name);
    mkdirSync(dir, { recursive: true });
    for (const [index, route] of cfg.routes.entries()) {
      const context = await browser.newContext({
        viewport: { width: size.width, height: size.height }, isMobile: size.mobile, hasTouch: size.mobile,
        deviceScaleFactor: size.scale, reducedMotion: 'reduce',
      });
      const page = await context.newPage();
      await page.goto(base + route.path, { waitUntil: 'load', timeout: 30_000 });
      await page.waitForSelector(route.waitFor ?? cfg.waitFor, { timeout: 15_000 });
      for (const step of route.steps ?? []) {
        if (step.click) await page.click(step.click);
        else if (step.fill) await page.fill(step.fill[0], step.fill[1]);
      }
      await page.waitForTimeout(route.settleMs ?? cfg.settleMs ?? 400);
      const file = join(dir, `${String(index + 1).padStart(2, '0')}-${slug(route.name)}.png`);
      await page.screenshot({ path: file });
      count++;
      await context.close();
    }
  }
} finally {
  await browser.close();
}
console.log(`screens: ${count} pictures in docs/screens`);
