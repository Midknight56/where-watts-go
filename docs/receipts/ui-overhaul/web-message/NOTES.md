# Messages and pinned controls, web (25 Nov 2026)

Test: `web/tests/e2e/toast-controls.spec.ts` (phone size, headless browser, not a real phone).

| Check | Before | After |
| --- | --- | --- |
| Copy on the note, then Back | the "Copied" message covered Open note on Bill check | it leaves with its screen |

On the same screen a message now sits above whatever is pinned at the bottom. It can still sit over page content for
up to 10 s, and taps pass through it. Android has no message box of this kind. Pictures: `before-back.png`,
`after-back.png`.
