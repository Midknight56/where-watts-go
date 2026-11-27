import { expect, test, type Page } from '@playwright/test';

declare global {
  interface Window {
    testWatch: { holding: boolean; reads: number; frames: Array<() => void> };
  }
}

// Hold real Firestore Listen packets so a read that started before Save can arrive after the write commits.
async function holdFirestoreWatch(page: Page) {
  await page.addInitScript(() => {
    const watch = { holding: false, reads: 0, frames: [] as Array<() => void> };
    window.testWatch = watch;
    const fetchResponse = window.fetch;
    window.fetch = async (input, init) => {
      const response = await fetchResponse(input, init);
      if (!response.body || !(input instanceof Request) || input.method !== 'GET' ||
        !response.url.startsWith('http://127.0.0.1:8081/google.firestore.v1.Firestore/Listen/channel')) return response;
      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      const stream = new ReadableStream<Uint8Array>({
        async start(controller) {
          while (true) {
            const { value, done } = await reader.read();
            if (done) break;
            if (watch.holding) {
              watch.frames.push(() => controller.enqueue(value));
              watch.reads += (decoder.decode(value, { stream: true }).match(/"targetChangeType":"CURRENT"/g) ?? []).length;
            } else controller.enqueue(value);
          }
          if (watch.holding) watch.frames.push(() => controller.close());
          else controller.close();
        },
        cancel: () => reader.cancel(),
      });
      return new Response(stream, { status: response.status, headers: response.headers });
    };
  });
}

test('Fridge stays visible after Save when a Firestore read arrives late', async ({ page, context }) => {
  await holdFirestoreWatch(page);
  // App Check has no emulator. Its SDK falls back to a dummy token when the debug exchange is blocked.
  await context.addInitScript(() => { Object.assign(globalThis, { FIREBASE_APPCHECK_DEBUG_TOKEN: 'emulator-only' }); });
  await context.route('**/*', route => new URL(route.request().url()).hostname === '127.0.0.1'
    ? route.continue() : route.abort());
  let signedInLocally = false;
  page.on('response', response => {
    const url = new URL(response.url());
    if (url.origin === 'http://127.0.0.1:9101' && url.pathname.endsWith('/accounts:signUp') && response.ok()) signedInLocally = true;
  });

  await page.goto('/');
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByLabel('Workspace name').fill('Home');
  await page.getByRole('button', { name: 'Start', exact: true }).click();
  await expect.poll(() => signedInLocally).toBe(true);
  await expect(page.getByRole('button', { name: 'All synced' })).toBeVisible({ timeout: 15_000 });
  await page.evaluate(() => { window.testWatch.holding = true; });
  await page.getByRole('button', { name: 'Add a thing', exact: true }).click();
  await page.getByText('Type the label', { exact: true }).click();
  await page.getByLabel('Thing', { exact: true }).fill('Fridge');
  await page.getByLabel('Watts', { exact: true }).fill('100');
  await page.getByLabel('Hours a day', { exact: true }).fill('24');
  await page.getByLabel('Runs part of the time?').fill('100');
  // The workspace has four child collections. Capture their replies while the workspace is still empty.
  await expect.poll(() => page.evaluate(() => window.testWatch.reads)).toBeGreaterThanOrEqual(4);
  const olderFrames = await page.evaluate(() => window.testWatch.frames.length);
  const uploaded = page.waitForResponse(response => {
    const url = new URL(response.url());
    return url.origin === 'http://127.0.0.1:8081' && url.pathname.endsWith('/documents:commit') &&
      (response.request().postData() ?? '').includes('/things/') && response.ok();
  });
  await page.getByRole('button', { name: 'Save', exact: true }).click();

  await expect(page).toHaveURL(/#\/thing\/[\da-f-]+$/);
  const detailUrl = page.url();
  const detail = page.locator('[data-screen="S5"]');
  const fridge = detail.getByRole('heading', { name: 'Fridge', exact: true });
  await expect(fridge).toBeVisible({ timeout: 4_000 });
  await uploaded;
  // Let sync acknowledge the write while the earlier reply is still in transit.
  await page.waitForTimeout(500);
  await page.evaluate(count => {
    for (const frame of window.testWatch.frames.splice(0, count)) frame();
  }, olderFrames);
  await page.waitForTimeout(500);
  await expect.soft(fridge).toBeVisible({ timeout: 4_000 });
  await page.evaluate(() => {
    window.testWatch.holding = false;
    for (const frame of window.testWatch.frames.splice(0)) frame();
  });
  await expect(page.getByRole('button', { name: 'All synced' })).toBeVisible({ timeout: 15_000 });

  await page.getByRole('button', { name: 'Back', exact: true }).click();
  await page.getByRole('button', { name: 'Fridge' }).click();
  await expect(page).toHaveURL(detailUrl);
  await expect(fridge).toBeVisible();
  await expect(detail.getByRole('button', { name: 'Edit', exact: true })).toBeVisible();
});
