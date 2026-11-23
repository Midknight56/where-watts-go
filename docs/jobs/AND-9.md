# Job AND-9: Where Watts Go Android domain (screens, logic, data)

Worktree: `C:\Users\adria\projects\where-watts-go-and9` (branch `and9`) of the repo
`C:\Users\adria\projects\where-watts-go` (scaffolded from the kit shell; package `com.midknightltd.wherewattsgo`;
`shared/` holds the draft). Write only `android/app/src/main/java/com/midknightltd/wherewattsgo/` and
`android/app/src/test/java/com/midknightltd/wherewattsgo/`, plus a camera dependency line in
`android/app/build.gradle.kts` if one is needed. Another worker does the web and the Firestore rules at the same
time: never touch `web/`, `firebase/`, `tools/`.

## Read first (read only)

- Spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-E-POWER-BILL.md`
  (sections 3 to 6, 9, 14).
- `shared/` of this repo: the TypeScript logic and the golden fixtures are the truth. Android ports the logic to
  Kotlin in `logic/` and must give the same answers on the same fixtures.
- The shell's Android app in this repo: `ui/` (Nav, Frame, Components, Strings, ScreensSetup, ScreensHome),
  `data/` (Workspace, Core, CoreActs, Features with an empty registry, FileJobStore), `logic/Shared.kt`.
- Models, read only: `C:\Users\adria\projects\highwater-list\android\app\src\main\java\com\midknightltd\highwaterlist\`
  (`logic/QuoteCheck.kt`, `logic/Money.kt`, `logic/AiChecks.kt`, `data/Features.kt`, `ui/PhotoInput.kt`,
  `ui/PhotoCrop.kt`) and its tests `logic/JourneyFixtureTest.kt`, `logic/QuoteCheckTest.kt`.

## Files

| Path (under the package) | What |
| --- | --- |
| `logic/Watts.kt`, `LabelCheck.kt`, `BillCheck.kt`, `MeterCheck.kt`, `HoursMatch.kt`, `RateCheck.kt`, `Slots.kt` | Kotlin ports of `shared/logic/*.ts`, same names and answers. Money in integer cents, kept as a ratio until shown, as the TypeScript does. |
| `data/Features.kt` | Feature ids are the answer schema names: `f1_label_text`, `f2_label`, `f3_hours`, `f4_bill`, `f5_meter`, `f6_rates`, `f7_cuts`, `f8_note` (labels `up.feature_<id>` in `shared/tables/strings.domain.en.json`). Register F1 to F8 with the spec's modes and the shared schemas and prompts. F4 ONLY_ON_DEVICE. |
| `data/Things.kt`, `Bills.kt`, `Readings.kt`, `Cards.kt` | Records with revision, the journal and sync like the shell's workspace; device only fields (`shared/tables/device_only.json`) never sync; a bill syncs with `split = null` (the live rules refuse any other split) and the device works the split out again from the bill and the things |
| `ui/ScreensSetup.kt`, `ui/ScreensHome.kt` | Replace the shell versions (keep the setup once guard and StartOnceTest green) |
| `ui/ScreensThing.kt`, `ScreensHours.kt`, `ScreensBills.kt`, `ScreensSplit.kt`, `ScreensCuts.kt`, `ScreensMeter.kt`, `ScreensBillCheck.kt`, `ScreensNote.kt`, `ScreensRates.kt`, `Camera.kt` | Spec screens S04 to S13; camera capture for labels (F1), bills (F4) and the meter (F5) |
| `ui/Nav.kt`, `ui/Strings.kt` | Routes and the domain strings table (`tables/strings.domain.en.json`) beside the shell table |

## Red tests first (write these, run them, show they fail, then build)

1. `logic/WattsFixtureTest.kt`: replays every case in `shared/fixtures/logic/*.json` and the golden cases of
   `shared/logic/golden.test.ts` (1,350 W x 8 h x 50% = 5.4 kWh; 30 days 162 kWh; $150.00 / 400 kWh; "$61 of your
   $150"; list under and over the bill).
2. `logic/LabelFixtureTest.kt`: all 40 cases of `shared/fixtures/ai/f2_labels.json`, the 15% flag, a value not on the
   label is blank. `logic/HoursFixtureTest.kt` (30 lines), `logic/BillFixtureTest.kt` (15 bills).
3. `logic/MeterTest.kt`: lower reading refused; over 200 kWh a day flags; both estimated bill paths.
4. `logic/SlotsTest.kt`: a model text with a digit is refused; slots filled by code; unfilled slot blocks export.
5. `data/PrivateFieldsTest.kt`: account_number, customer_name and service_address never appear in a sync payload or
   a cloud body; F4 makes 0 cloud calls with cloud on; a photo goes up only after a yes.
6. `data/SplitSyncTest.kt`: a bill and its things go through a sync round trip (fake remote): the synced bill holds
   split null, and a second core that pulls them shows the same split (same slices, same "$61 of your $150").
7. `ui/WattsStringKeysTest.kt`: every key the new screens use is in the strings tables, and `typed_words.py` passes.
8. `data/JourneyTest.kt`: happy path (5 things, the bill, the split line, a cut list) and bad path (no model, offline,
   list over the bill) through the core with fakes.

## Done check (from the worktree root)

Hold the Gradle lock first: write `aw-firebase-watts AND-9` into `C:\Users\adria\projects\gradle.lock`, wait while
another lane holds it, delete it after.

```bash
(cd android && ./gradlew :app:testDebugUnitTest)
python C:/Users/adria/projects/hybrid-kit/android/tools/typed_words.py .
(cd android && ./gradlew :app:assembleRelease)
node tools/gates/wiring_gate.mjs --platform android
node tools/gates/model_gate.mjs
```

`assembleRelease` runs `releaseCheck`. The lane runs the start check on the emulator after review.

`assembleRelease` signs with the note in `C:\Users\adria\.cloudflare\`. Never open, read or print that note or the
keystore. The shell's own tests must stay green: they build every workspace with
`shared/fixtures/workspace_fields.sample.json` merged in. Never edit a shell test to make it pass; if one fails
for a reason that is not your code, stop and say which one in your final message.

## Must not

- Touch `web/`, `ios/`, `firebase/`, `tools/`, `shared/` (a needed shared change: stop and say it in your final
  message), or `android/kit/`.
- Type screen text in `ui/*.kt` (all text from the strings tables), hard code colours (job 13), or put any number
  the model wrote on screen.
- Run `connectedDebugAndroidTest`, start an emulator, or open any window.
- Commit. Leave the changes in the worktree; the lane reviews and commits.
- Start a helper agent. Do all the work yourself. Never call spawn_agent.
