import { test, expect } from '@playwright/test';
import { completeSetup } from './app-setup';

test('a model check that never answers does not hold up the first screen', async ({ page }) => {
  await page.addInitScript(() => {
    const never = () => new Promise<never>(() => {});
    Object.defineProperty(globalThis, 'LanguageModel', {
      value: { availability: never, create: never },
    });
  });
  await page.goto('/', { waitUntil: 'commit' });
  await expect(page.getByRole('heading', { name: 'See where your power goes' })).toBeVisible({ timeout: 1500 });

  await page.getByRole('button', { name: 'Skip' }).click();
  await completeSetup(page);
  await page.getByRole('button', { name: 'More', exact: true }).click();
  await page.getByRole('button', { name: 'On device model' }).click();

  const checking = page.getByText('Checking the on device model.', { exact: true });
  const modelActions = page.getByRole('button', { name: /^(Get the model|Try it)$/ });
  await expect(checking).toBeVisible();
  await expect(modelActions).toHaveCount(0);

  await expect(page.getByText('Could not check the on device model. Try again.')).toBeVisible({ timeout: 7000 });
  await page.getByRole('button', { name: 'Check again' }).click();
  await expect(checking).toBeVisible();
  await expect(modelActions).toHaveCount(0);
});

test('the unavailable model shows its reason and status', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen).toContainText('No on device model here.');
  await expect(screen.locator('[data-state="model-missing"]')).toBeInViewport();
});

test('the available model can be checked on this device', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=available#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen.locator('[data-state="model-missing"]')).toHaveCount(0);
  await screen.getByRole('button', { name: 'Try it' }).click();
  await expect(screen).toContainText('On this device');
});

// With no model, "Check again" checks again and then says so by the button, and a screen reader reads it out; before,
// the press showed nothing.
test('Check again with no model says it is still missing, read out to screen readers', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  const live = screen.locator('[data-live="gate-check"]');
  await expect(live).toHaveAttribute('role', 'status');
  await expect(live).toHaveText('');
  await screen.getByRole('button', { name: 'Check again', exact: true }).click();
  await expect(live).toHaveText('Still no on device model here. Type the values yourself, or turn on Cloud help in More.');
  await expect(screen.locator('[data-line="still-none"]')).toBeVisible();
  await expect(screen.locator('[data-line="still-none"]')).toHaveText('Still no on device model here. Type the values yourself, or turn on Cloud help in More.');
});
