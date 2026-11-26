import { test, expect, type Page } from '@playwright/test';

// While the model writes, a Write button says Writing, as on iPhone. On web both said Reading (25 Nov 2026, seen on
// the cut list in a film take). The model is held open, so the busy words stay on screen.
async function holdModel(page: Page) {
  await page.evaluate(() => {
    const shell = (window as unknown as { __shell: typeof import('../../src/app/core').app }).__shell;
    const never = () => new Promise<never>(() => {});
    shell.demo!.model = () => ({ generate: never, stream: never });
  });
}

test('the cut list button says Writing while the model writes', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&watts-demo=1&device=available#/cut-list');
  const screen = page.locator('[data-screen="S9"]');
  await expect(screen.getByRole('button', { name: 'Write', exact: true })).toBeEnabled();
  await holdModel(page);
  await screen.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(screen.getByRole('button', { name: 'Writing', exact: true })).toBeDisabled();
});

test('the note button says Writing while the model writes', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&watts-demo=1&device=available#/meter');
  await page.getByRole('button', { name: 'Bill check' }).click();
  await page.getByRole('button', { name: 'Open note' }).click();
  const screen = page.locator('[data-screen="S12"]');
  await expect(screen.getByRole('button', { name: 'Write', exact: true })).toBeEnabled();
  await holdModel(page);
  await screen.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(screen.getByRole('button', { name: 'Writing', exact: true })).toBeDisabled();
});
