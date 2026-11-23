# iOS kit carry into Where Watts Go: work in progress (23 Nov, stopped for the night)

Not built and not tested yet. Do not merge.

Done on this branch:
- ios/Kit/Sources copied from kit 87cc8ce (kit main 5604e66 plus branches ios-read-limit 7ff4ed3 and ios-kit-tour 8744e26).
- The 4 kit commits applied to the renamed shell files; every reject fixed by hand (sync, link, theme, app, gate).
- WWG rows move to the table's collection kinds (things, bills, readings, cards). Photo keys keep the record kind.
- WWG domain colours now use theme roles: copper = accent, saving green = device_text, unexplained = line,
  slices = accent, error, device_text, cloud_text, wait_text. Lead: if slice colours should stay, add them to
  shared/tables/theme.json and the theme loader reads them.

Left to do, in order:
1. WattsSyncRulesTests lines 29 and 54 still read "bill/" and "card/" keys: change to "bills/" and "cards/".
2. Build, fix errors, run unit, UI and logic tests, all gates.
3. The 4 review notes: realistic test names (not SAMPLE or DUMMY; check what prodGuard needs), Photo and
   Pick a typical value on Add a thing (or say why not), a label on the reading kind picker, Copper wire pictures.
4. Then CMH job 10 on count-my-hours main a80e531 or newer.
