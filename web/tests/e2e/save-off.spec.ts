// A disabled main button looks off, as on Android and the board: a dashed edge that can be seen, not the main fill,
// and words that can be read (4.5 to 1). It was a filled orange button with grey words (24 Nov 2026).
import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';

test.use({ viewport: { width: 390, height: 844 } });

for (const scheme of ['light', 'dark'] as const) {
  test(`a disabled Save is dashed, not filled, and readable (${scheme})`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await page.goto('/?fake=1#/setup');
    await completeSetup(page);
    await page.goto('/?fake=1&watts-demo#/home');
    await expect(page.locator('[data-row="thing"]').first()).toBeVisible();
    await page.evaluate(() => { location.hash = '#/hours'; });
    const save = page.getByRole('button', { name: 'Save', exact: true });
    await expect(save).toBeDisabled();
    const look = await save.evaluate((button) => {
      const probe = document.createElement('div');
      probe.style.background = 'var(--main)';
      document.body.append(probe);
      const main = getComputedStyle(probe).backgroundColor;
      probe.remove();
      const s = getComputedStyle(button);
      const channels = (c: string) => (c.match(/[\d.]+/g) ?? []).map(Number);
      const light = (c: string) => {
        const [r, g, b] = channels(c).slice(0, 3).map((v) => { const x = v / 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; });
        return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
      };
      const [hi, lo] = [light(s.color), light(s.backgroundColor)].sort((a, b) => b - a);
      return { main, background: s.backgroundColor, style: s.borderTopStyle, edgeAlpha: channels(s.borderTopColor)[3] ?? 1,
        contrast: (hi! + 0.05) / (lo! + 0.05) };
    });
    expect(look.background, 'not the main fill').not.toBe(look.main);
    expect(look.style, 'a dashed edge').toBe('dashed');
    expect(look.edgeAlpha, 'the edge can be seen').toBe(1);
    expect(look.contrast, 'the words can be read').toBeGreaterThanOrEqual(4.5);
  });
}
