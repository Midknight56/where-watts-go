import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { resolve } from 'node:path';
import labels from '../../../shared/fixtures/ai/f2_labels.json' with { type: 'json' };
import hours from '../../../shared/fixtures/ai/f3_lines.json' with { type: 'json' };
import rates from '../../../shared/fixtures/ai/f6_rates.json' with { type: 'json' };

const label = labels.cases.find(entry => entry.name === 'air conditioner')!;
const lamp = labels.cases.find(entry => entry.name === 'lamp')!;
const hoursLine = hours.cases.find(entry => entry.name === 'TV about 4 hours')!;
const schedule = rates.cases.find(entry => entry.name === 'two exact quotes')!;

const scripts = [
  { match: label.text, answer: label.answer },
  { match: lamp.text, answer: { ...lamp.answer, volts: { value: null, quote: '' } } },
  { match: hoursLine.line, answer: hoursLine.answer },
  { match: 'Return cuts with one entry.', answer: { cuts: [{ thing_name: 'A/C', text: 'Start with the A/C.' }] } },
  { match: schedule.schedule, answer: schedule.answer },
].map(({ match, answer }) => ({ match, steps: [{ text: JSON.stringify(answer) }] }));

const things = [
  ['Fridge', '100', '24', '100'],
  ['Fan', '100', '8', '100'],
  ['TV', '200', '2', '100'],
  ['Light', '100', '12', '100'],
] as const;

const controls = (page: Page) => ({
  button: (name: string) => page.getByRole('button', { name, exact: true }),
  field: (name: string) => page.getByLabel(name, { exact: true }),
  heading: (name: string) => page.getByRole('heading', { name, exact: true }),
  words: (value: string) => page.getByText(value, { exact: true }),
  preview: page.getByRole('dialog', { name: 'What goes up', exact: true }),
});

const judgeStep = (page: Page, testInfo: TestInfo) =>
  (number: number, title: string, action: (picture: (extra?: string) => Promise<Buffer>) => Promise<void>) =>
    test.step(`${number}. ${title}`, () => action((extra = '') => page.screenshot({
      // UPDATE_JUDGE_SHOTS=1 (the submission picture tool) saves the phone walk where that tool reads it.
      path: process.env.UPDATE_JUDGE_SHOTS === '1' && testInfo.project.name === 'phone'
        ? resolve('..', 'docs', 'screens', 'judge', `step-${number}${extra}.png`)
        : resolve('..', 'docs', 'judge-walk', testInfo.project.name, `step-${number}${extra}.png`),
      fullPage: false,
    })));

async function openWalk(page: Page, device: 'available' | 'no_api') {
  // Decorate the test build's existing model factory before the app loads it.
  await page.route(/\/assets\/demoBackend-[^/]+\.js$/, async route => {
    const original = new URL(route.request().url());
    original.searchParams.set('original', '1');
    await route.fulfill({
      contentType: 'text/javascript',
      body: `
        import { createDemoBackend as originalFactory } from ${JSON.stringify(original.href)};
        export { demoLanguageModel } from ${JSON.stringify(original.href)};
        export function createDemoBackend(options) {
          const demo = originalFactory(options);
          demo.scripts.push(...${JSON.stringify(scripts)});
          return demo;
        }
      `,
    });
  });
  await page.goto(`/?fake=1&device=${device}`);
}

async function takeTour(page: Page) {
  const { button, heading } = controls(page);
  await expect(heading('See where your power goes')).toBeVisible();
  await expect(page.getByText('See what each thing in your home costs on your power bill.')).toBeVisible();
  await button('Next').click();
  await expect(heading('Works with no signal')).toBeVisible();
  await button('Next').click();
  await expect(heading('You choose what syncs')).toBeVisible();
}

async function setUpHome(page: Page) {
  const { button, field, heading } = controls(page);
  await button('Start').click();
  await expect(heading('Name your workspace')).toBeVisible();
  await field('Workspace name').fill('Home');
  await field('Money').selectOption('USD');
  await button('Start').click();
  await expect(heading('Home')).toBeVisible();
}

test('a judge can read a label on the device before turning on Cloud help', async ({ page }, testInfo) => {
  const { button, field, heading, words, preview } = controls(page);
  const step = judgeStep(page, testInfo);
  await openWalk(page, 'available');
  await takeTour(page);
  await setUpHome(page);

  await step(3, 'Read a label on this device', async picture => {
    await button('Add a thing').click();
    await button('Type the label').click();
    await field('Type the label').fill(lamp.text);
    await button('Read label').click();
    await expect(words('On this device')).toBeVisible();
    await expect(field('Watts')).toHaveValue('7.5');
    await expect(words('This value is missing from the label.')).toHaveCount(0);
    await expect(preview).toHaveCount(0);
    await picture();
    await button('Back').click();
    await expect(heading('Home')).toBeVisible();
  });
});

test('a judge can follow the web walk with Cloud help', async ({ page }, testInfo) => {
  const { button, field, heading, words, preview } = controls(page);
  const cloudChip = words('In the cloud');
  const send = async () => {
    await expect(preview).toBeVisible();
    await preview.getByRole('button', { name: 'Send', exact: true }).click();
  };
  const back = () => button('Back').click();
  const step = judgeStep(page, testInfo);
  await openWalk(page, 'no_api');

  await step(1, 'Take the tour', async picture => {
    await takeTour(page);
    await picture();
  });
  await step(2, 'Set up Home', async picture => {
    await setUpHome(page);
    await picture();
  });

  await step(4, 'Turn on Cloud help', async picture => {
    await button('More').click();
    const cloud = page.getByRole('switch', { name: 'Cloud help', exact: true });
    await expect(cloud).not.toBeChecked();
    await cloud.click();
    await button('Continue').click();
    await expect(heading('What goes up')).toBeVisible();
    await page.getByRole('group', { name: 'Are you 18 or older?', exact: true })
      .getByRole('button', { name: 'Yes', exact: true }).click();
    await field('Where do you live?').selectOption({ label: 'United States' });
    await button('Continue').click();
    await expect(cloud).toBeChecked();
    await picture();
  });

  await step(5, 'Read the A/C label and add four things', async picture => {
    await button('Home').click();
    await button('Add a thing').click();
    await button('Type the label').click();
    await field('Type the label').fill(label.text);
    await button('Read label').click();
    await expect(preview).toBeVisible();
    await expect(preview.getByText(label.text)).toBeVisible();
    await send();
    await expect(cloudChip).toBeVisible();
    await expect(field('Watts')).toHaveValue('1350');
    await field('Thing').fill('A/C');
    await field('Hours a day').fill('8');
    await field('Runs part of the time?').fill('50');
    await picture();
    await button('Save').click();
    await expect(heading('A/C')).toBeVisible();
    await expect(words('1,350 W').first()).toBeVisible();
    await back();
    for (const [name, watts, hours, duty] of things) {
      await button('Add a thing').click();
      await button('Type the label').click();
      await field('Thing').fill(name);
      await field('Watts').fill(watts);
      await field('Hours a day').fill(hours);
      await field('Runs part of the time?').fill(duty);
      await button('Save').click();
      await expect(heading(name)).toBeVisible();
      await back();
    }
    await expect(button('A/C')).toBeVisible();
    for (const [name] of things) await expect(button(name)).toBeVisible();
  });

  await step(6, 'Read an hours line', async picture => {
    await button('Hours').click();
    await field('Hours').fill(hoursLine.line);
    await button('Read hours').click();
    await send();
    await expect(cloudChip).toBeVisible();
    const confirm = page.getByRole('button', { name: /^TV .* 4 h .* Confirm$/ });
    await expect(confirm).toBeVisible();
    await picture();
    await confirm.click();
    await expect(field('TV')).toHaveValue('4');
    await expect(field('A/C')).toHaveValue('8');
    await button('Save').click();
    await expect(heading('Home')).toBeVisible();
  });

  await step(7, 'Type the bill and see the split', async picture => {
    await button('Add a bill').click();
    await button('Type the bill').click();
    await field('Bill start date').fill('2026-10-01');
    await field('Bill end date').fill('2026-10-31');
    await field('Energy used').fill('400');
    await field('Total amount').fill('150.00');
    await field('How the bill got the reading').selectOption({ label: 'Estimated' });
    await button('Save').click();
    await expect(button('See the split')).toBeVisible();
    await button('See the split').click();
    await expect(heading('Split')).toBeVisible();
    await expect(page.getByText('The A/C is $61 of your $150.', { exact: true })).toBeVisible();
    await expect(page.getByText('Your list explains 318 of 400 kWh.', { exact: true })).toBeVisible();
    await expect(page.locator('[data-row="unexplained"]').getByText('Unexplained', { exact: true })).toBeVisible();
    await picture();
  });

  await step(8, 'Write cuts and mark one done', async picture => {
    await back();
    await button('Cut list').click();
    await button('Write').click();
    await send();
    // The app writes every cut from the numbers; the model's one sentence says where to start, with its side.
    await expect(page.getByText('Start with the A/C.', { exact: true })).toBeVisible();
    await expect(page.getByText('In the cloud', { exact: true })).toBeVisible();
    const fanCut = page.getByRole('article').filter({ has: heading('Fan') });
    await expect(fanCut.getByText('Run it 7 hours a day instead of 8 to save about 3 kWh and $1 a month.', { exact: true })).toBeVisible();
    const cuts = button('Mark done');
    await expect(cuts.first()).toBeVisible();
    const count = await cuts.count();
    expect(count).toBeGreaterThanOrEqual(3);
    expect(count).toBeLessThanOrEqual(5);
    await cuts.first().click();
    await expect(button('Mark as not done')).toBeVisible();
    await picture();
  });

  await step(9, 'Add a meter reading, check the bill and open the note', async picture => {
    await back();
    // Meter is a tab (redesign of 24 Nov 2026).
    await page.locator('.tabbar').getByRole('button', { name: 'Meter', exact: true }).click();
    await button('Type a reading').click();
    await field('Date').fill('2026-10-31');
    await field('Reading').fill('1000');
    await button('Save').click();
    await expect(page.getByText(/Oct 31.*1,?000/)).toBeVisible();
    await picture('a');
    await button('Bill check').click();
    await expect(heading('Bill check')).toBeVisible();
    await expect(page.getByText('The bill says it was estimated.', { exact: true })).toBeVisible();
    await button('Open note').click();
    await expect(heading('Note to provider')).toBeVisible();
    await field('Your name').fill('Alex Lee');
    await field('Account number').fill('12345');
    await expect(heading('Please check my power bill')).toBeVisible();
    await expect(page.getByText(/bill dated Oct 31, 2026/)).toBeVisible();
    await expect(button('Copy')).toBeEnabled();
    await picture();
  });

  await step(10, 'Read a public rate schedule', async picture => {
    await back();
    await expect(heading('Bill check')).toBeVisible();
    await back();
    // Rates sits on the Bills tab (redesign of 24 Nov 2026), where Bill check goes back to.
    await button('Rates').click();
    await field('Paste the schedule').fill(schedule.schedule);
    await button('Read schedule').click();
    await expect(preview).toBeVisible();
    await picture('a');
    await send();
    for (const card of schedule.expect) {
      const article = page.getByRole('article').filter({ hasText: card.quote });
      await expect(article.getByText(card.quote, { exact: true })).toBeVisible();
      await expect(article.getByText('In the cloud', { exact: true })).toBeVisible();
    }
    await picture();
  });

  await step(11, 'Review the Ledger and Delete my data', async picture => {
    await button('More').click();
    await expect(page.getByRole('switch', { name: 'Cloud help', exact: true })).toBeChecked();
    await button('Ledger').click();
    await expect(heading('Ledger')).toBeVisible();
    // A narrow screen shows each feature as a stacked record (label: value); a wide one shows the table.
    const records = page.locator('[data-ledger] dl.table-record');
    const stacked = await records.first().isVisible().catch(() => false);
    if (stacked) {
      await expect(records.first().locator('dt')).toContainText(['On this device:', 'In the cloud:']);
    } else {
      await expect(page.getByRole('columnheader', { name: 'On this device', exact: true })).toBeVisible();
      await expect(page.getByRole('columnheader', { name: 'In the cloud', exact: true })).toBeVisible();
    }
    for (const feature of ['Label values', 'Hours line', 'Cut list', 'Rate schedule']) {
      if (stacked) {
        const record = records.filter({ has: page.locator('dd', { hasText: new RegExp(`^${feature}$`) }) });
        await expect(record.locator('dd')).toHaveText([feature, '0', '1', '0', '0']);
      } else {
        const row = page.getByRole('row').filter({ has: page.getByRole('rowheader', { name: feature, exact: true }) });
        await expect(row.getByRole('cell')).toHaveText(['0', '1', '0', '0']);
      }
    }
    await picture();
    await back();
    await button('Delete my data').click();
    await expect(page.getByRole('dialog', { name: 'Delete your data' })).toBeVisible();
  });
});
