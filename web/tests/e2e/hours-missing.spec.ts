// A thing the typed line names that got no hours ("... all night") is shown and asked for, never silently left out.
import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';

test.use({ viewport: { width: 390, height: 844 } });

test('a named thing with no hours gets a row, gone once its slider is set', async ({ page }) => {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
  await page.goto('/?fake=1&device=available&watts-demo#/home');
  await expect(page.locator('[data-row="thing"]').first()).toBeVisible();
  await page.evaluate(() => { location.hash = '#/hours'; });
  const screen = page.locator('[data-screen="S6"]');
  const slider = screen.locator('input[type="range"]').first();
  const id = await slider.getAttribute('id');
  const name = (await screen.locator(`label[for="${id}"]`).innerText()).trim();
  const line = `${name} all night`;
  await page.evaluate(list => { (window as unknown as { __shell: { demo: { scripts: unknown[] } } }).__shell.demo.scripts.push(...list); },
    [{ match: line, steps: [{ text: '{"items":[]}' }] }]);
  await screen.getByRole('textbox').fill(line);
  await screen.getByRole('button', { name: 'Read hours', exact: true }).click();
  const row = screen.locator('[data-unread]');
  await expect(row.getByRole('heading', { name, exact: true })).toBeVisible();
  await expect(row.getByText('No hours read. Set them below.', { exact: true })).toBeVisible();
  await slider.fill('6');
  await expect(row).toHaveCount(0);
});
