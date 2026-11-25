import { expect, test } from '@playwright/test';

// A field hint reads as a hint, not as typed text: lighter than typed text (about 15 to 1) but still 4.5 to 1 or more.
// The browser's own grey was 4.2 to 1 on the light page.
function ratio(a: number[], b: number[]) {
  const lum = (c: number[]) => {
    const [r, g, bl] = c.map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; });
    return 0.2126 * r + 0.7152 * g + 0.0722 * bl;
  };
  const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

for (const scheme of ['light', 'dark'] as const) {
  test(`a field hint is lighter than typed text and readable (${scheme})`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await page.goto('/?fake=1#/home');
    const { hint, field } = await page.evaluate(() => {
      const input = document.createElement('textarea');
      input.className = 'input';
      input.placeholder = 'Fan all night';
      document.body.append(input);
      const nums = (s: string) => {
        const c = document.createElement('canvas').getContext('2d')!;
        c.fillStyle = s; c.fillRect(0, 0, 1, 1);
        return [...c.getImageData(0, 0, 1, 1).data.slice(0, 3)];
      };
      return { hint: nums(getComputedStyle(input, '::placeholder').color), field: nums(getComputedStyle(input).backgroundColor) };
    });
    const r = ratio(hint, field);
    expect(r, `the hint is ${r.toFixed(2)} to 1 on the field`).toBeGreaterThanOrEqual(4.5);
    expect(r, `the hint is ${r.toFixed(2)} to 1 on the field`).toBeLessThanOrEqual(8);
  });
}
