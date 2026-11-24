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

// With no model, "Check again" checks again and then says so by the button, with what to do instead; before, the press
// showed nothing.
test('Check again with no model says it is still missing and what to do instead', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/model');
  const screen = page.locator('[data-screen="S20"]');
  await expect(screen.getByText('Still no on device model here. Type the values yourself, or turn on Cloud help in More.')).toHaveCount(0);
  await screen.getByRole('button', { name: 'Check again', exact: true }).click();
  await expect(screen.getByRole('status')).toHaveText('Still no on device model here. Type the values yourself, or turn on Cloud help in More.');
});
