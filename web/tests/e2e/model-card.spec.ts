import { test, expect } from '@playwright/test';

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
