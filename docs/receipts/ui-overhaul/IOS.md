# Where Watts Go iPhone (UI overhaul)

Each picture: the board frame (left), the iPhone Air simulator in light (middle) and in dark (right). Debug build,
`-fresh -watts <state>`, online.

| Picture | Board | State |
| --- | --- | --- |
| ios-01-home.png | 01 Home | S03.bill |
| ios-02-thing.png | 02 A thing | S05 |
| ios-03-cut-list.png | 03 Cut list | S09 |
| ios-04-bill-check.png | 04 Bill check | S11.ready (meter read, your meter reading) |
| ios-04-bill-check-estimated.png | 04 Bill check | S11.estimated (notice band, Open note pinned) |

Words and behaviour are as before. Where the build has more or fewer words than the board (the A thing screen shows
the label source and no energy row; Bill check keeps See the split and Edit; the bill card shows the end reading only),
the build's words stay.

## What changed

- Kit shell parts merged in (kit 2260b79 and 965d1c6): two row header, chips with icon and word, grid tab bar, pinned
  bottom bar, list card rows, dashed off buttons, the dark colour thread fix.
- Albert Sans replaces Atkinson Hyperlegible Next and JetBrains Mono on iPhone (OFL, NOTICE updated). Albert Sans has
  no tabular figures feature (no `tnum` in the font, 8 digit widths), so digits stay proportional.
- Icons: Material Symbols Outlined 300, cut to 44 icons (tools/symbols.py, UI/symbols.txt).
- Task screens (every opened route) drop the tab header and tab bar; the next step is pinned (Edit, Save, Open note).
- Active tab: filled icon, heavy label, a 3 point copper rule on top.
- Home: the answer with the cost in copper, the meter card with a ringed meter, the copper wire and a hatched, dashed
  unexplained share; Hours, See the split and Cut list as list rows.
- A thing: the facts down a copper wire, the monthly cost large in copper words.
- Cut list: Write outlined with its icon, Mark done filled with a check.
- Bill check: an estimated bill shows as a notice band; the bill and your meter as two cards, yours edged in copper.
- The app mark and icon are drawn in code from the board's icon shapes (the handoff SVG and PNG are not shipped).

## Second pass (lead's notes)

- Home: the copper wire is one line from the meter ring down past each thing, then dashed on to Unexplained. Each row
  draws only its branch. Test: WireTests.
- Bill check, meter read: See the split and Edit are pinned side by side at the bottom, as Open note is on an estimated
  bill (they stack at the largest text). On an estimated bill they stay in the page under the readings. Test:
  BillCheckBarTests.

## Third pass (lead's notes)

- Home: Hours, See the split and Cut list draw their icons in the copper accent, as the board does. Test: LinkIconTests.
- The header mark and the home screen icon are the Where Watts Go board icon (kit AppTile and tools/app_mark.py; the
  SVG's metadata block was dropped, 0 credential words in the written files). The drawn mark stays as the fallback.
