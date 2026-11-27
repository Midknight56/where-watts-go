import { test, expect, type Page } from '@playwright/test';

// After the first load, move between screens by the hash only. A reload would start a new in-memory test cloud,
// and the shell's pull then removes synced records that cloud does not hold (a real cloud keeps them).
async function go(page: Page, hash: string) {
  await page.evaluate((next) => { location.hash = next; }, hash);
}

async function setUp(page: Page) {
  await page.goto('/?fake=1&device=no_api#/setup');
  await page.getByLabel('Workspace name').fill('Home');
  await page.getByLabel('Money').selectOption('USD');
  await page.getByRole('button', { name: 'Start', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Home', exact: true })).toBeVisible();
}

async function enterThing(page: Page, name: string, watts: string, hours: string, duty: string) {
  const screen = page.locator('[data-screen="S4"]');
  await screen.getByText('Type the label', { exact: true }).click();
  await screen.getByLabel('Thing', { exact: true }).fill(name);
  await screen.getByLabel('Watts', { exact: true }).fill(watts);
  await screen.getByLabel('Hours a day', { exact: true }).fill(hours);
  await screen.getByLabel('Runs part of the time?').fill(duty);
  return screen;
}

async function addThing(page: Page, name: string, watts: string, hours: string, duty: string) {
  await go(page, '#/add-thing');
  const screen = await enterThing(page, name, watts, hours, duty);
  await screen.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.locator('[data-screen="S5"]').getByRole('heading', { name, exact: true })).toBeVisible();
}

async function addBill(page: Page) {
  await go(page, '#/bills');
  const screen = page.locator('[data-screen="S7"]');
  await screen.getByText('Type the bill', { exact: true }).click();
  await screen.getByLabel('Bill start date').fill('2026-10-01');
  await screen.getByLabel('Bill end date').fill('2026-10-31');
  await screen.getByLabel('Energy used').fill('400');
  await screen.getByLabel('Total amount').fill('150.00');
  await screen.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(screen.getByRole('button', { name: 'See the split', exact: true })).toBeVisible();
}

test('Save opens the Fridge details even when an older refresh finishes late', async ({ page }) => {
  await page.goto('/?fake=1&offline=1&device=no_api#/home');
  await page.getByRole('button', { name: 'Add a thing', exact: true }).click();
  const form = await enterThing(page, 'Fridge', '100', '24', '100');
  await page.evaluate(async () => {
    const { repo, store } = (window as unknown as { __shell: typeof import('../../src/app/core').app }).__shell;
    const read = store.all;
    const captured = Promise.withResolvers<void>();
    const held = Promise.withResolvers<void>();
    // Keep the rows from a refresh that started before Save. Let that read finish after Save publishes its rows.
    store.all = async <T>(table: Parameters<typeof read>[0]) => {
      store.all = read;
      const rows = await read<T>(table);
      captured.resolve();
      await held.promise;
      return rows;
    };
    const unsubscribe = repo.subscribe(({ things }) => {
      if (!things.some(thing => thing.name === 'Fridge')) return;
      unsubscribe();
      held.resolve();
    });
    void repo.load();
    await captured.promise;
  });
  await form.getByRole('button', { name: 'Save', exact: true }).click();
  const detail = page.locator('[data-screen="S5"]');
  await expect(detail.getByRole('heading', { name: 'Fridge', exact: true })).toBeVisible();
  for (const value of ['100 W', '24 h', '100%', '2.4 kWh a day']) {
    await expect(detail.getByText(value, { exact: true })).toBeVisible();
  }
  await page.getByRole('button', { name: 'Back', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Fridge', exact: true })).toBeVisible();
});

test('five things add up to the worked bill split and a cut list', async ({ page }) => {
  await setUp(page);
  await addThing(page, 'A/C', '1350', '8', '50');
  await addThing(page, 'Fridge', '100', '24', '100');
  await addThing(page, 'Fan', '100', '8', '100');
  await addThing(page, 'TV', '200', '4', '100');
  await addThing(page, 'Light', '100', '12', '100');
  await go(page, '#/home');
  await expect(page.getByText(/kWh a day/).first()).toBeVisible();
  await addBill(page);
  await page.getByRole('button', { name: 'See the split', exact: true }).click();
  await expect(page.getByText('Costs are estimates from the label and your hours.')).toHaveCount(1);
  await expect(page.getByText('The A/C is $61 of your $150.')).toBeVisible();
  await expect(page.getByText('Your list explains 318 of 400 kWh.')).toBeVisible();
  await expect(page.getByText('Unexplained', { exact: true })).toBeVisible();
  await go(page, '#/cut-list');
  const cuts = page.getByRole('button', { name: 'Mark done', exact: true });
  expect(await cuts.count()).toBeGreaterThanOrEqual(3);
  expect(await cuts.count()).toBeLessThanOrEqual(5);
  await cuts.first().click();
  await expect(page.getByRole('button', { name: 'Mark as not done', exact: true })).toBeVisible();
});

test('an unreadable label can use typed values with the model and network unavailable', async ({ page }) => {
  await setUp(page);
  await addBill(page);
  await page.goto('/?fake=1&device=no_api#/add-thing');
  await page.context().setOffline(true);
  const screen = page.locator('[data-screen="S4"]');
  await expect(screen.getByRole('button', { name: 'Photo', exact: true })).toHaveCount(0);
  await expect(screen.getByText('Pick a typical value', { exact: true })).toBeVisible();
  await screen.getByText('Type the label', { exact: true }).click();
  await screen.getByLabel('Type the label', { exact: true }).fill('???');
  await screen.getByLabel('Thing', { exact: true }).fill('Heater');
  await screen.getByLabel('Watts', { exact: true }).fill('1500');
  await screen.getByLabel('Hours a day', { exact: true }).fill('24');
  await screen.getByLabel('Runs part of the time?').fill('100');
  await screen.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.locator('[data-screen="S5"]')).toBeVisible();
  await page.evaluate(() => { location.hash = '#/home'; });
  await page.getByRole('button', { name: 'See the split', exact: true }).click();
  await expect(page.getByText('Your list adds up to 1,080 kWh. The bill shows 400 kWh.')).toBeVisible();
  await expect(page.getByText('Unexplained', { exact: true })).toHaveCount(0);
});


test('a queued public schedule waits offline and keeps only quotes from the schedule', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&consent=yes&device=no_api#/rates');
  await expect(page.getByRole('heading', { name: 'Rates' })).toBeVisible();
  await page.waitForFunction(() => {
    const shell = (window as unknown as { __shell: typeof import('../../src/app/core').app }).__shell;
    return shell.state.freshFetch && shell.state.consent.adult === 'yes';
  });
  const quote = 'The fixed charge is $9.';
  await page.evaluate(quote => {
    const shell = (window as unknown as { __shell: typeof import('../../src/app/core').app }).__shell;
    shell.demo!.scripts.push({ match: quote, steps: [{ text: JSON.stringify({
      cards: [{ topic: 'fixed_charge', quote }, { topic: 'tax', quote: 'There is no tax.' }],
    }) }] });
  }, quote);
  await page.context().setOffline(true);
  await page.getByLabel('Paste the schedule').fill(quote);
  await page.getByRole('button', { name: 'Queue schedule' }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Send', exact: true }).click();
  await expect(page.getByText('Waiting for a connection.', { exact: true })).toBeVisible();
  await page.context().setOffline(false);
  await expect(page.getByRole('blockquote').filter({ hasText: quote })).toBeVisible();
  await expect(page.getByText('There is no tax.')).toHaveCount(0);
});

test('a lower meter reading is refused and an estimated bill opens a local note', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace&watts-demo=1#/meter');
  await expect(page.getByText(/Oct 31.*1000/)).toBeVisible();
  await page.getByRole('button', { name: 'Type a reading' }).click();
  await page.getByLabel('Date', { exact: true }).fill('2026-11-01');
  await page.getByLabel('Reading', { exact: true }).fill('999');
  await page.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.getByText('This reading is lower than the last one.')).toBeVisible();
  await page.getByRole('button', { name: 'Bill check' }).click();
  await expect(page.getByText('The bill says it was estimated.')).toBeVisible();
  await page.getByRole('button', { name: 'Open note' }).click();
  const copy = page.getByRole('button', { name: 'Copy', exact: true });
  await expect(copy).toBeEnabled();
  await expect(page.getByText(/SAMPLE CUSTOMER/)).toBeVisible();
  await expect(page.getByText(/bill dated Oct 31, 2026/)).toBeVisible();
  await page.getByLabel('Account number').fill('');
  await expect(copy).toBeDisabled();
  await expect(page.getByRole('button', { name: 'Share', exact: true })).toBeDisabled();
});
