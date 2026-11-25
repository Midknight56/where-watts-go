// A phone model answered "1. **Circle**" and the screen showed the asterisks. A model's words are shown as plain text:
// the marks go, the words stay. The unit tests (model-words.test.ts) cover every other place.
import { expect, test } from '@playwright/test';

test.use({ viewport: { width: 390, height: 844 } });

test('Try it shows the answer without markdown marks', async ({ page }, info) => {
  await page.goto('/?fake=1&seed=workspace&device=available#/model');
  await expect(page.getByRole('button', { name: 'Try it' })).toBeVisible();
  // The test build's fake model takes this as its next answer.
  await page.evaluate(() => {
    (window as unknown as { __shell: { demo: { scripts: unknown[] } } }).__shell.demo.scripts.push({ match: '', steps: [{ text: '1. **Circle**\n2. *Square*' }] });
  });
  await page.getByRole('button', { name: 'Try it' }).click();
  const shown = page.locator('[data-try] .pre-line');
  await expect(shown).toBeVisible();
  await page.screenshot({ path: `test-results/plain-answer/try-it-${info.project.name}.png` });
  expect(await shown.textContent()).toBe('1. Circle\n2. Square');
});
