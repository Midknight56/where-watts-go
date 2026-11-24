// The frame of the 24 Nov 2026 redesign: header row 1 is Back (or the app icon and name) with the two status chips,
// each an icon and a word; the screen's large title comes first in the screen; tabs are an icon over a label, the
// active one with the filled icon.
import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';
import { ICONS } from '../../src/ui/icons.gen';
import appInfo from '../../../shared/tables/app.json' with { type: 'json' };

test.beforeEach(async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
});

test('home: app name and two chips with an icon and a word each', async ({ page }) => {
  const top = page.locator('header.topbar');
  await expect(top.locator('.mark-name')).toHaveText(appInfo.app_name);
  for (const chip of ['signal', 'sync']) {
    const c = top.locator(`[data-chip="${chip}"]`);
    await expect(c.locator('svg.icon')).toHaveCount(1);
    await expect(c.locator('.chip-label')).not.toHaveText('');
  }
  // Each chip sits in a 44 high hit area; the visible pill is smaller.
  await expect(top.locator('.chip-hit')).toHaveCount(2);
  for (const hit of await top.locator('.chip-hit').all()) expect((await hit.boundingBox())!.height).toBeGreaterThanOrEqual(44);
  await expect(page.locator('[data-screen="S3"] h1.head-title')).toHaveText('Home');
});

test('a screen with Back puts it in row 1, in place of the app name', async ({ page }) => {
  await page.goto('/?fake=1#/ledger');
  const top = page.locator('header.topbar');
  const back = top.getByRole('button', { name: 'Back' });
  await expect(back.locator('svg[data-icon="arrow_back"]')).toHaveCount(1);
  await expect(top.locator('.mark-name')).toHaveCount(0);
  await back.click();
  await expect(page).toHaveURL(/#\/more/);
  await expect(top.locator('.mark-name')).toHaveText(appInfo.app_name);
});

test('tabs: icon over label, the active one filled', async ({ page, isMobile }) => {
  test.skip(!isMobile, 'the desktop rail puts the icon beside the label');
  const active = page.locator('.tabbar .tab[aria-current="page"]');
  await expect(active.locator('svg path')).toHaveAttribute('d', ICONS['home-fill']);
  const other = page.locator('.tabbar .tab:not([aria-current])', { hasText: 'More' });
  await expect(other.locator('svg path')).toHaveAttribute('d', ICONS['more_horiz']);
  const icon = (await active.locator('svg').boundingBox())!;
  const label = (await active.locator('.tab-label').boundingBox())!;
  expect(icon.y + icon.height).toBeLessThanOrEqual(label.y + 1);
});
