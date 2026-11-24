// A task screen (a form with one next step) pins that step in a bar at the bottom, and the tab bar steps aside, as on the
// board. A screen with no single next step keeps the tab bar.
import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';

const LABEL_TYPE = 'Type the label';

test.use({ viewport: { width: 390, height: 844 } });

test.beforeEach(async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  await completeSetup(page);
});

async function pinned(page: import('@playwright/test').Page) {
  await expect(page.locator('[data-bottom-action]')).toHaveCount(1);
  await expect(page.locator('.tabbar')).toBeHidden();
}

async function plain(page: import('@playwright/test').Page) {
  await expect(page.locator('[data-bottom-action]')).toHaveCount(0);
  await expect(page.locator('.tabbar')).toBeVisible();
}

test('the forms pin their Save and hide the tab bar', async ({ page }) => {
  await page.goto('/?fake=1#/add-thing');
  await plain(page);
  await page.getByRole('button', { name: LABEL_TYPE }).click();
  await pinned(page);
  await expect(page.locator('[data-bottom-action]').getByRole('button', { name: 'Save' })).toBeVisible();

  // Hours has something to save only when there are things: the demo data (opened on Home) adds the A/C.
  await page.goto('/?fake=1&watts-demo#/home');
  await expect(page.locator('[data-row="thing"]').first()).toBeVisible();
  await page.evaluate(() => { location.hash = '#/hours'; });
  await pinned(page);

  await page.evaluate(() => { location.hash = '#/bills'; });
  await plain(page);
  await page.getByRole('button', { name: 'Type the bill' }).click();
  await pinned(page);

  await page.evaluate(() => { location.hash = '#/meter'; });
  await plain(page);
  await page.getByRole('button', { name: 'Type a reading' }).click();
  await pinned(page);
});

test('the other screens keep the tab bar', async ({ page }) => {
  for (const route of ['home', 'bills', 'cut-list', 'more', 'about']) {
    await page.goto(`/?fake=1#/${route}`);
    await plain(page);
  }
});
