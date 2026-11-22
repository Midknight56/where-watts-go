import { test, expect, type Page } from '@playwright/test';

// Every route opens with a saved workspace, with no script error.
const ROUTES = { home: 'S3', more: 'S19', model: 'S20', up: 'S21', ledger: 'S22', about: 'S23', conflicts: 'Conflicts' };

function watch(page: Page) {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(`pageerror: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(`console: ${m.text()}`); });
  return errors;
}

test('first open goes to the tour', async ({ page }) => {
  const errors = watch(page);
  await page.goto('/?fake=1');
  await expect(page.locator('[data-screen="S1"]')).toBeVisible();
  expect(errors).toEqual([]);
});

for (const [r, screen] of Object.entries(ROUTES)) {
  test(`route ${r} opens with no error`, async ({ page }) => {
    const errors = watch(page);
    await page.goto(`/?fake=1&seed=workspace#/${r}`);
    await expect(page.locator('main [data-screen=' + JSON.stringify(screen) + ']')).toBeVisible();
    expect(errors).toEqual([]);
  });
}

test('setup saves a named workspace and a reload goes straight home', async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  const screen = page.locator('[data-screen="S2"]');
  await expect(screen.getByRole('textbox')).toHaveCount(1);
  await screen.getByRole('textbox', { name: 'Workspace name' }).fill('My workspace');
  await screen.getByRole('button', { name: 'Start', exact: true }).click();
  const home = page.locator('[data-screen="S3"]');
  await expect(home.getByRole('heading', { name: 'Home' })).toBeVisible();
  await expect(home.getByText('Your workspace is ready.')).toBeVisible();
  await page.goto('/?fake=1#/tour');
  await expect(home).toBeVisible();
});
