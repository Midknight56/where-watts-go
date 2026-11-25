# WWG iPhone side chip: brief (25 Nov 2026)

Work only in this worktree (`/Users/adrian/projects/wwg-side-chip`, branch `ios-wwg-side-chip`). Commit locally. Do not push.

## The job

Web shows the side chip ("On this device" or "In the cloud") after each model read: label, bill, hours, cut list, meter,
note and rate cards. iPhone shows it only on the model screen's Try it. Add the existing iPhone chip
(`SourceChip` in `ios/WhereWattsGo/UI/Components.swift`) after each of those reads, with the same words and in the same
place as web. Read the web code under `web/src` first to find each place and its rule (for example when the chip hides
for typed or built in values). Each read on iPhone already gets an answer with a side (see `answer.chip` style code in
other apps, and `WattsThing.side`).

Red first: write UI tests (XCUITest, `ios/WhereWattsGoUITests/SideChipTests.swift`) that open each read with
`-fresh -fakeModel` and the `-watts <screen>` launch switch (see `ios/WhereWattsGo/Domain/Data/WattsDebug.swift`) and
expect the chip after the read. Run them on the old code and keep the failure text. Then fix the app, not the test.

## Machine

- `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; run `xcodegen -q` in `ios/` first.
- Simulator: only `ios3-iPhone17` (178CAC63-FD35-4352-885F-D259067F88E0). Use no other simulator.
- One build folder: `-derivedDataPath /Users/adrian/projects/build-wwg-side-chip`.
- Run `df -h /` before each test run.

## Rules

- No secret or token in code, logs or commits. Stage named files only. Never stage `ios/Package.resolved`.
- No AI tool named in commits, code or docs. No attribution lines. No dashes in user facing words.
- End with `docs/IOS-SIDE-CHIP-REPORT.md`: each place, the red failure text, the green counts, and the commit.
