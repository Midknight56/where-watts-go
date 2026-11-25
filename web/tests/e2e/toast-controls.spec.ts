// A message leaves with its screen, and it lies on no pinned control.
import { expect, test } from '@playwright/test';

test('the copied message lies on no pinned control and leaves with its screen', async ({ page, context }, info) => {
  test.skip(info.project.name !== 'phone');
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  await page.goto('/?fake=1&seed=workspace&watts-demo=1#/note');
  const copy = page.getByRole('button', { name: 'Copy', exact: true });
  await copy.waitFor();
  if (await copy.isDisabled()) await page.getByRole('button', { name: 'Write', exact: true }).click();
  await copy.click();
  await expect(page.locator('.toast')).toBeVisible();
  const covered = await page.evaluate(() => {
    const box = document.querySelector('.toast')!.getBoundingClientRect();
    return [...document.querySelectorAll<HTMLElement>('.tabbar button, .bottom-action button')].filter((b) => {
      const r = b.getBoundingClientRect();
      return r.height > 0 && r.left < box.right && r.right > box.left && r.top < box.bottom && r.bottom > box.top;
    }).map((b) => b.innerText.trim());
  });
  expect(covered).toEqual([]);
  await page.getByRole('button', { name: 'Back', exact: true }).click();
  await expect(page.locator('.toast')).toHaveCount(0, { timeout: 2000 });
});
