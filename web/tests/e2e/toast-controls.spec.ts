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

test('a message moves to the top, at its own height, when a sheet opens', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone');
  await page.goto('/?fake=1&seed=workspace&device=no_api#/model');
  const how = page.getByRole('button', { name: 'How to turn it on', exact: true });
  await how.waitFor();
  // A message that arrives while the person is on the model screen; its help sheet opens without the screen being
  // drawn again from the top.
  await page.evaluate(() => {
    const app = (window as unknown as { __shell: { state: Record<string, unknown>; subs: Set<(s: unknown) => void> } }).__shell;
    app.state = { ...app.state, toast: { text: 'Done' } };
    app.subs.forEach((cb) => cb(app.state));
  });
  const before = (await page.locator('.toast').boundingBox())!;
  await how.click();
  await expect(page.getByRole('dialog')).toBeVisible();
  const after = (await page.locator('.toast').boundingBox())!;
  expect(after.height, JSON.stringify({ before, after })).toBeLessThanOrEqual(before.height + 1);
  expect(after.y, JSON.stringify({ before, after })).toBeLessThan(40);
});
