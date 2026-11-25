# Keyboard open, Android (25 Nov 2026)

320 x 568 dp, text at 200%, status bar 24 dp, navigation bar 48 dp, model download bar, 260 dp keyboard. Layout test
on the PC, not a real phone. Test: `android/app/src/test/.../ui/KeyboardRoomTest.kt` (13 forms).

| Forms | Before | After |
| --- | --- | --- |
| more workspace, more delete step 2, bill pasted, cuts, note, rates | the page over the keyboard was 95 dp | 142 dp or more; every field and main button shows whole |
| the other 7 forms | pass | pass |

Change: above 1.3 times text size the tabs hide while the keyboard is up, and a pinned bar that would leave the page
under a quarter of the screen scrolls with the page.
