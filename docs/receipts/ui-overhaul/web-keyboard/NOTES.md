# Keyboard open, web (25 Nov 2026)

320 x 568, text at 200%, 260 px keyboard (308 px of screen left), headless browser, not a real phone.
Test: `web/tests/e2e/keyboard-320.spec.ts`. It walks Setup and every screen of `layout.routes.json` that has a text
field (9 screens).

| Screen | Before | After |
| --- | --- | --- |
| Add thing, Hours, Duty percent, Bills, Meter log | the pinned Save bar covered the field in use | whole, nothing on it |
| Setup, Cut list, Provider note, Rates | whole, nothing on it | unchanged |

Change: on a screen 480 px high or less, the pinned step bar scrolls with the page. Pictures: `before-*.png` and
`after-*.png`.
