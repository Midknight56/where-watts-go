// At 200% text the chosen value of a drop down list reads whole. A native list never wraps: at 320 px a long choice ran
// under the kit's arrow. A list too narrow for its value shows the value in full under it, at the person's own text size
// (the text is not shrunk). Every screen of the app with a list is walked, each list on its longest choice.
import { expect, test, type Page } from '@playwright/test';

/** Each element's own text size doubled, as Android's largest text does to px sizes (as reach-320). */
async function largest(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(250);
}

/** Each drop down on screen whose chosen words show whole nowhere: not in its box and not under it. */
const unread = (page: Page) => page.locator('select').evaluateAll((all) => (all as HTMLSelectElement[]).flatMap((el) => {
  if (!el.getClientRects().length) return [];
  const words = el.selectedOptions[0]?.text.trim() ?? '';
  const cs = getComputedStyle(el);
  const ctx = document.createElement('canvas').getContext('2d')!;
  ctx.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
  const room = el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
  if (ctx.measureText(words).width <= room + 1) return [];
  const under = el.closest('.select-wrap')?.querySelector('[data-select-whole]') as HTMLElement | null;
  if (under && under.textContent === words && under.getClientRects().length && under.scrollWidth <= under.clientWidth + 1
    && under.getBoundingClientRect().right <= document.documentElement.clientWidth + 1) return [];
  return [`"${words}": ${Math.round(ctx.measureText(words).width)} px in ${Math.round(room)}`];
}));

/** Each arrow stays inside its own list's box when the line under it shows. */
const arrowsOut = (page: Page) => page.locator('.select-wrap').evaluateAll((wraps) => wraps.filter((wrap) => {
  const box = wrap.querySelector('select')!.getBoundingClientRect();
  const arrow = wrap.querySelector('.icon')!.getBoundingClientRect();
  return box.height > 0 && !(arrow.top >= box.top - 1 && arrow.bottom <= box.bottom + 1);
}).length);

/** Picks each list's longest choice. */
async function longestChoices(page: Page) {
  const lists = page.locator('select');
  for (let i = 0; i < await lists.count(); i++) {
    const value = await lists.nth(i).evaluate((el) => [...(el as HTMLSelectElement).options]
      .sort((a, b) => b.text.trim().length - a.text.trim().length)[0]!.value);
    await lists.nth(i).selectOption(value);
  }
  await page.waitForTimeout(200);
}

const SCREENS: { name: string; open: (page: Page) => Promise<void> }[] = [
  { name: 'setup', open: async (page) => { await page.goto('/?fake=1#/setup'); } },
  { name: 'typical value', open: async (page) => {
    await page.goto('/?fake=1&seed=workspace#/add-thing');
    await page.getByRole('button', { name: 'Pick a typical value', exact: true }).click();
  } },
  { name: 'bill', open: async (page) => {
    await page.goto('/?fake=1&seed=workspace#/bills');
    await page.getByRole('button', { name: 'Type the bill', exact: true }).click();
  } },
  { name: 'cut list', open: async (page) => {
    await page.goto('/?fake=1&seed=workspace&watts-demo#/home');
    await expect(page.locator('[data-row="thing"]').first()).toBeVisible();
    await page.evaluate(() => { location.hash = '#/cut-list'; });
  } },
  { name: 'country', open: async (page) => { await page.goto('/?fake=1&seed=workspace#/up?ask=1'); } },
];

for (const width of [320, 390]) {
  for (const screen of SCREENS) {
    test(`the ${screen.name} list reads whole at ${width} px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 700 });
      await screen.open(page);
      const list = page.getByRole('combobox').first();
      await expect(list).toBeVisible();
      await largest(page);
      expect(await unread(page)).toEqual([]);
      await longestChoices(page);
      expect(await unread(page)).toEqual([]);
      expect(await arrowsOut(page)).toBe(0);
      // Mid screen first, clear of the pinned tab bar.
      await page.locator('.select-wrap').last().evaluate((el) => el.scrollIntoView({ block: 'center' }));
      await page.locator('.field', { has: page.locator('.select-wrap') }).last()
        .screenshot({ path: `test-results/select-whole/${screen.name.replace(/ /g, '-')}-${test.info().project.name}-${width}.png` });
    });
  }
}

test('a list that fits shows its words once', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 700 });
  await page.goto('/?fake=1&seed=workspace#/up?ask=1');
  await expect(page.getByRole('combobox').first()).toBeVisible();
  await expect(page.locator('[data-select-whole]')).toHaveCount(0);
});
