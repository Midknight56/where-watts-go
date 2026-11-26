import { expect, test } from '@playwright/test';
import labels from '../../../shared/fixtures/ai/f2_labels.json' with { type: 'json' };

test('Read label sends the judge’s A/C label to the cloud with permission and no browser model', async ({ page }) => {
  const label = 'A/C rated input 1,350 W';
  const answer = labels.cases.find(entry => entry.text === label)!.answer;
  await page.goto('/?fake=1&seed=workspace&consent=yes&device=no_api#/add-thing');
  await page.waitForFunction(() => {
    // The app may not be up yet: wait for it.
    const state = (window as unknown as { __shell?: typeof import('../../src/app/core').app }).__shell?.state;
    return state?.freshFetch && state.gate.kind === 'no_api' && state.consent.cloud_help_on;
  });
  await page.evaluate(({ label, answer }) => {
    const { demo } = (window as unknown as { __shell: typeof import('../../src/app/core').app }).__shell;
    demo!.scripts.push({ match: label, steps: [{ text: JSON.stringify(answer) }] });
  }, { label, answer });

  const screen = page.locator('[data-screen="S4"]');
  await screen.getByRole('button', { name: 'Type the label', exact: true }).click();
  await screen.getByLabel('Type the label', { exact: true }).fill(label);
  await expect(screen.locator('[data-state="model-missing"]')).toHaveCount(0);
  await screen.getByRole('button', { name: 'Read label', exact: true }).click();

  const preview = page.getByRole('dialog', { name: 'What goes up', exact: true });
  await expect(preview.locator('[data-payload]')).toContainText(label);
  await preview.getByRole('button', { name: 'Send', exact: true }).click();
  await expect(screen.getByLabel('Watts', { exact: true })).toHaveValue('1350');
  await expect(screen.getByText('In the cloud', { exact: true })).toBeVisible();
});
