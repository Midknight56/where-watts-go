# Drop down lists at the largest text (25 Nov 2026)

Chrome on this PC, 320 and 390 px wide, every text doubled. A native list never wraps its chosen words.

| Screen | Before | After |
| --- | --- | --- |
| Pick a typical value, 320 px | 298 px of words in 224 | whole words under the list |
| Country, 320 px | 222 px in 190 | whole words under the list |
| Country, 390 px ("Trinidad and Tobago") | 319 px in 260 | whole words under the list |

Test: `web/tests/e2e/select-whole.spec.ts` walks all 5 lists, each on its longest choice. 4 cases failed before the
fix. Picture: `lists-after-200-text.png`.
