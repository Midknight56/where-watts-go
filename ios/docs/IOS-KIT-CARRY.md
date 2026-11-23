# iOS kit carry into Where Watts Go (23 Nov)

Branch ios-kit-carry-2, made from main c375864. It first reverts c375864 (the revert of the early carry),
then adds the finished work. Not merged; the lead merges.

What came in:
- ios/Kit/Sources copied from kit 1c86f11 (kit main 1d9cf7a plus DEVICE-READ-LIMIT-IOS). KIT_COMMIT names it.
- The kit shell commits applied to the renamed shell files (sync table, account link, theme file, tour lines,
  bounded device read). Every reject fixed by hand.
- WWG rows use the table's collection kinds: things, bills, readings, cards. Photo keys keep the record kind.
- Colours come from shared/tables/theme.json (Copper wire). Domain colours map to theme roles until the kit
  theme gets a "series" list: copper = accent, saving green = device_text, unexplained = line,
  slices = accent, error, device_text, cloud_text, wait_text.
- The shell id is AppInfo.shellId, built from parts, so the rename step cannot turn it into the app id
  (kit branch ios-carry-fixes). Before this fix the carried app thought it was the shell.

Review notes from the lead:
1. Test and picture data use Alex Lee, account 12345, 12 Elm Street. The prodGuard markers only apply to web builds.
2. Add a thing offers Photo and Pick a typical value. The screen already reads the same data as web and
   Android: Photo when cloud help is allowed and online, typical values when typical.json has rows (35).
   The old picture came from the no model test path. Picture S04-all-ways shows all 3 ways.
3. The reading kind picker on the bill screen has a plain label above it (S07.kind.label).
4. Copper wire colours: see above.
