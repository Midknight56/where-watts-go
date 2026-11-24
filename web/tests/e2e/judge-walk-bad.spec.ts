import { expect, test } from '@playwright/test';

test('a judge can save an unreadable label offline and see an over bill warning', async ({ page }) => {
  const button = (name: string) => page.getByRole('button', { name, exact: true });
  const field = (name: string) => page.getByLabel(name, { exact: true });
  const words = (value: string) => page.getByText(value, { exact: true });

  await page.goto('/?fake=1&device=no_api');
  await button('Skip').click();
  await field('Workspace name').fill('Home');
  await field('Money').selectOption('USD');
  await button('Start').click();

  await button('Add a bill').click();
  await button('Type the bill').click();
  await field('Bill start date').fill('2026-10-01');
  await field('Bill end date').fill('2026-10-31');
  await field('Energy used').fill('400');
  await field('Total amount').fill('150.00');
  await button('Save').click();
  await expect(button('See the split')).toBeVisible();
  // Bills is a tab (redesign of 24 Nov 2026): the Home tab goes back.
  await page.locator('.tabbar').getByRole('button', { name: 'Home', exact: true }).click();

  await page.context().setOffline(true);
  await expect(words('Offline')).toBeVisible();
  await button('Add a thing').click();
  await expect(words('Type the label or pick a typical value.')).toBeVisible();
  await button('Type the label').click();
  await field('Type the label').fill('???');
  await expect(button('Read label')).toHaveCount(0);
  await field('Thing').fill('Heater');
  await field('Watts').fill('1500');
  await field('Hours a day').fill('24');
  await field('Runs part of the time?').fill('100');
  await button('Save').click();
  await expect(page.getByRole('heading', { name: 'Heater', exact: true })).toBeVisible();
  await expect(words('1,500 W')).toBeVisible();
  await expect(words('Typed value')).toBeVisible();

  await button('Back').click();
  await button('See the split').click();
  await expect(page.getByRole('heading', { name: 'Split', exact: true })).toBeVisible();
  await expect(words('Your list adds up to 1,080 kWh. The bill shows 400 kWh.')).toBeVisible();
  await expect(words('Unexplained')).toHaveCount(0);
});
