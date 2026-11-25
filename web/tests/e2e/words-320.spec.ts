// No word is cut in two at 320 px with the text doubled. Every screen of layout.routes.json opens at 320 x 568, each
// element's own text size is doubled (as the phone's largest text does), and every visible word must sit on one line
// inside the screen. A break after a hyphen or a slash is a normal line break, so those parts count as words of their
// own. The first test plants a split word and a word past the screen, to show the check can fail.
import { expect, test, type Page } from '@playwright/test';
import config from '../../../layout.routes.json' with { type: 'json' };
import { completeSetup } from './app-setup';

type Step = { click?: string; waitFor?: string; eval?: string };
const routes = config.routes as Array<{ name: string; path: string; steps?: Step[] }>;

// The screen's own width: a phone browser widens its page to fit what overflows, so the page's width proves nothing.
const SCREEN = 320;

test.use({ viewport: { width: SCREEN, height: 568 } });

/** Every visible word that is split across two lines, or runs past the screen. Runs in the page. */
function cutWords(screenWidth: number) {
  const out: string[] = [];
  const sideScroll = (from: Element) => {
    for (let e: Element | null = from; e && e !== document.body; e = e.parentElement) {
      if (/(auto|scroll)/.test(getComputedStyle(e).overflowX) && e.scrollWidth > e.clientWidth + 1) return true;
    }
    return false;
  };
  const range = document.createRange();
  const dialog = [...document.querySelectorAll('[role=dialog], [role=alertdialog]')].at(-1);
  const walker = document.createTreeWalker(dialog ?? document.body, NodeFilter.SHOW_TEXT);
  for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
    const el = node.parentElement!;
    if (!node.data.trim() || el.closest('script, style, noscript, svg title, svg desc')) continue;
    if (getComputedStyle(el).visibility !== 'visible') continue;
    let box: Element | null = el;
    while (box && getComputedStyle(box).display === 'contents') box = box.parentElement;
    if (!box?.checkVisibility({ opacityProperty: true })) continue;
    for (const word of node.data.matchAll(/[^\s\-/]+[-/]?/gu)) {
      range.setStart(node, word.index);
      range.setEnd(node, word.index + word[0].length);
      const rects = [...range.getClientRects()].filter((r) => r.width > 0 && r.height > 0);
      const split = rects.length > 1 && rects.some((r) => Math.abs(r.top - rects[0]!.top) > 1);
      // A word that runs past the screen is cut too (a heading or a button that may not break its words), as is one
      // that runs past the edge of its own box, or one a person must scroll sideways to read.
      const offScreen = !split && rects.some((r) => r.right > screenWidth + 0.5);
      let holder: Element | null = el;
      while (holder && /^(inline|contents)$/.test(getComputedStyle(holder).display)) holder = holder.parentElement;
      const hs = getComputedStyle(holder!);
      const edge = holder!.getBoundingClientRect().right - parseFloat(hs.paddingRight) - parseFloat(hs.borderRightWidth);
      const offBox = !split && !offScreen && rects.some((r) => r.right > edge + 1.5);
      if (!split && !offScreen && !offBox) continue;
      const kind = split ? 'split' : sideScroll(el) ? 'scrolls sideways' : offScreen ? 'past the screen' : 'past its box';
      const wide = Math.round(rects.reduce((sum, r) => sum + r.width, 0));
      const where = `${el.tagName.toLowerCase()}.${el.className} (${Math.round(el.getBoundingClientRect().width)} px wide)`;
      out.push(`${kind}: "${word[0]}" (${wide} px) in ${where}`);
    }
  }
  return out;
}

/**
 * Doubles every element's own text size, as the phone's largest text does to px sizes. A screen may rebuild a part
 * after the text grows (a table that turns into a list), and the new part has its plain size again, so the pass runs
 * twice. Each pass clears the earlier one in the same step, so nothing is doubled twice.
 */
async function doubled(page: Page) {
  for (let pass = 0; pass < 2; pass++) {
    await page.evaluate(() => {
      const els = [...document.querySelectorAll('body *')] as HTMLElement[];
      for (const el of els) if (el.dataset.doubled) { el.style.removeProperty('font-size'); delete el.dataset.doubled; }
      const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
      els.forEach((el, i) => {
        if (!sizes[i]) return;
        el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important');
        el.dataset.doubled = '1';
      });
    });
    await page.waitForTimeout(200);
  }
}

/** Visible words still under 24 px after doubling (the app's smallest size is 12 px or more). Runs in the page. */
function smallWords() {
  return [...document.querySelectorAll('main *')].filter((el) => {
    if (![...el.childNodes].some((n) => n.nodeType === 3 && n.textContent!.trim()) || !el.checkVisibility()) return false;
    return parseFloat(getComputedStyle(el).fontSize) < 24;
  }).map((el) => `${el.tagName.toLowerCase()}.${el.className} ${getComputedStyle(el).fontSize} "${el.textContent!.trim().slice(0, 30)}"`);
}

async function open(page: Page, route: (typeof routes)[number]) {
  await page.goto(route.path);
  await page.waitForSelector(config.waitFor, { timeout: 15_000 });
  for (const step of route.steps ?? []) {
    if (step.click) await page.click(step.click);
    else if (step.waitFor) await page.waitForSelector(step.waitFor, { timeout: 15_000 });
    else if (step.eval) await page.evaluate(step.eval);
  }
  await page.waitForTimeout(config.settleMs);
  await doubled(page);
}

test('the check sees a split word and a word past the screen', async ({ page }) => {
  await open(page, { name: 'About', path: '/?fake=1#/about' });
  await page.evaluate(() => document.querySelector('main')!.insertAdjacentHTML('afterbegin',
    '<p style="width:4ch;overflow-wrap:anywhere">Counterrevolutionaries</p><p style="white-space:nowrap">Uninterruptedwordsthatneverwrapanywhereatall</p><h2 style="width:3ch;white-space:nowrap">Workspace</h2>'));
  const found = (await page.evaluate(cutWords, SCREEN)).join(' | ');
  expect(found).toContain('split: "Counterrevolutionaries"');
  expect(found).toContain('past the screen: "Uninterrupted');
  expect(found).toContain('past its box: "Workspace"');
});

for (const route of routes) {
  test(`no word is cut in two: ${route.name}`, async ({ page }) => {
    await open(page, route);
    expect(await page.evaluate(smallWords), 'every word on the screen is at double size').toEqual([]);
    const cut = await page.evaluate(cutWords, SCREEN);
    if (cut.length) await page.screenshot({ path: `test-results/words-320-${route.name.replace(/\W+/g, '-')}.png`, fullPage: true });
    expect(cut).toEqual([]);
  });
}

// The sample data loads on Home, so these open Home first and then each screen, with things and a bill on it.
async function withData(page: Page, hash: string) {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
  await page.goto('/?fake=1&device=available&watts-demo#/home');
  await page.waitForSelector('[data-row="thing"]', { timeout: 15_000 });
  await page.evaluate((to) => { location.hash = to; }, hash);
  await page.waitForSelector(config.waitFor, { timeout: 15_000 });
  await page.waitForTimeout(config.settleMs);
}

for (const screen of ['home', 'hours', 'bills', 'split', 'cut-list', 'meter', 'bill-check', 'note', 'rates', 'ledger', 'more']) {
  test(`no word is cut in two with data: ${screen}`, async ({ page }) => {
    await withData(page, `#/${screen}`);
    await doubled(page);
    const cut = await page.evaluate(cutWords, SCREEN);
    if (cut.length) await page.screenshot({ path: `test-results/words-320-data-${screen}.png`, fullPage: true });
    expect(cut).toEqual([]);
  });
}

test('no word is cut in two with data: a thing', async ({ page }) => {
  await withData(page, '#/home');
  await page.locator('[data-row="thing"]').first().click();
  await page.waitForTimeout(config.settleMs);
  await doubled(page);
  expect(await page.evaluate(cutWords, SCREEN)).toEqual([]);
});

test('no word is cut in two with data: the hours pick row', async ({ page }) => {
  await withData(page, '#/hours');
  await page.evaluate(() => {
    (window as unknown as { __shell: { demo: { scripts: unknown[] } } }).__shell.demo.scripts.push(
      { match: 'desk fan', steps: [{ text: JSON.stringify({ items: [{ thing_name: 'desk fan', hours_per_day: 10 }] }) }] });
  });
  await page.locator('[data-screen="S6"] textarea').fill('desk fan for 10 hours');
  await page.getByRole('button', { name: 'Read hours', exact: true }).click();
  await page.waitForSelector('[data-pick]');
  await doubled(page);
  expect(await page.evaluate(cutWords, SCREEN)).toEqual([]);
});

test('no word is cut in two with data: the upload sheet', async ({ page }) => {
  await withData(page, '#/rates');
  await page.locator('#rate-schedule').fill('Energy charge 0.25 per kWh. Service charge 10 a month.');
  await page.getByRole('button', { name: 'Read schedule', exact: true }).click();
  await page.waitForSelector('[role=dialog]');
  await doubled(page);
  const cut = await page.evaluate(cutWords, SCREEN);
  if (cut.length) await page.screenshot({ path: 'test-results/words-320-sheet.png', fullPage: true });
  expect(cut).toEqual([]);
});
