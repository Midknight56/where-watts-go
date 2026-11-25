// A typed name that is none of the things must not read as the app's own choice (24 Nov 2026, a phone walk: "desk fan"
// showed one button "Fridge 10 h"). The row names what was typed with its hours, asks which thing it is, offers each
// thing by name only, and "None of these" drops the row without changing any thing's hours.
import { expect, test, type Page } from '@playwright/test';
import { completeSetup } from './app-setup';

const LINE = 'desk fan for 10 hours';
const scripts = [{ match: LINE, steps: [{ text: JSON.stringify({ items: [{ thing_name: 'desk fan', hours_per_day: 10 }] }) }] }];

test.use({ viewport: { width: 390, height: 844 } });

async function readTheLine(page: Page) {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
  await page.goto('/?fake=1&device=available&watts-demo#/home');
  await expect(page.locator('[data-row="thing"]').first()).toBeVisible();
  await page.evaluate(() => { location.hash = '#/hours'; });
  // The test build's fake model takes this line's answer (app.demo, exposed on test builds only).
  await page.evaluate(list => { (window as unknown as { __shell: { demo: { scripts: unknown[] } } }).__shell.demo.scripts.push(...list); }, scripts);
  const screen = page.locator('[data-screen="S6"]');
  await screen.getByRole('textbox').fill(LINE);
  await screen.getByRole('button', { name: 'Read hours', exact: true }).click();
  const row = screen.locator('[data-pick]');
  await expect(row).toBeVisible();
  return { screen, row };
}

const sliders = (page: Page) => page.locator('[data-screen="S6"] input[type="range"]').evaluateAll(
  els => els.map(el => (el as HTMLInputElement).value));

test('a pick row names what was typed, asks, and never puts hours on a button', async ({ page }) => {
  const { screen, row } = await readTheLine(page);
  await expect(row.getByRole('heading', { name: 'desk fan, 10 h', exact: true })).toBeVisible();
  await expect(row.getByText('Which of your things is it?', { exact: true })).toBeVisible();
  const names = await row.getByRole('button').allInnerTexts();
  expect(names.at(-1)).toBe('None of these');
  expect(names.length).toBeGreaterThan(1);
  for (const name of names) expect(name).not.toMatch(/\d+ h\b/);
  await expect(screen.locator('select')).toHaveCount(0);
});

test('None of these drops the row and changes no hours', async ({ page }) => {
  const { screen, row } = await readTheLine(page);
  const before = await sliders(page);
  await row.getByRole('button', { name: 'None of these', exact: true }).click();
  await expect(screen.locator('[data-pick]')).toHaveCount(0);
  expect(await sliders(page)).toEqual(before);
  await expect(page.getByRole('button', { name: 'Save', exact: true })).toBeDisabled();
});

test('picking a thing sets its hours and drops the row', async ({ page }) => {
  const { screen, row } = await readTheLine(page);
  await row.getByRole('button').first().click();
  await expect(screen.locator('[data-pick]')).toHaveCount(0);
  expect((await sliders(page))[0]).toBe('10');
  await expect(page.getByRole('button', { name: 'Save', exact: true })).toBeEnabled();
});
