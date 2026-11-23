# Job WEB-8: Where Watts Go web domain (screens S02 to S13, logic use, repo)

Worktree: `C:\Users\adria\projects\where-watts-go-web8` (branch `web8`) of the repo
`C:\Users\adria\projects\where-watts-go` (scaffolded from the kit shell; `shared/` holds the draft from
`where-watts-go-shared-draft`). Write only the files listed under "Files". Another worker does Android
(`android/`) and the Firestore rules (`firebase/`, `tools/rules-test/`) at the same time: never touch them.

## Read first (read only)

- Spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-E-POWER-BILL.md`
  (sections 3, 4, 5, 6, 9, 14). Shared rules: `WORK-PLAN-NEW-APPS.md` Part 1 in the same folder.
- `shared/` of this repo: all logic, checks, schemas, prompts, strings (`tables/strings.domain.en.json`), events
  (`tables/events.domain.json`). Use these. Never copy a formula or a check into web code: import it from
  `@shared/logic/*`.
- The shell's web app in this repo (`web/src`): screens S01, S02 (shell setup), S03 (placeholder home), S19 to S23,
  `ai/features.ts` (empty registry), `data/repo.ts` (workspace only), `app/route.ts`, `ui/parts.tsx`.
- Style and camera models, read only: `C:\Users\adria\projects\highwater-list\web\src\screens\S05Photo.tsx`,
  `S06Line.tsx`, `S07Item.tsx`, `web/src/ai/features.ts`, `web/src/data/repo.ts`, `web/tests/unit/*.test.ts`,
  `web/tests/e2e/journeys.spec.ts`.

## Files

| Path | What |
| --- | --- |
| `web/src/screens/S02Setup.tsx` | Replace the shell setup: currency, then a first bill or a first thing; runs once (keep the shell's setup once guard and its test green) |
| `web/src/screens/S03Home.tsx` | Replace the placeholder: the bar (each thing's slice, the grey unexplained slice), Add a thing, Add a bill, Cut list; no bill yet shows kWh only; the estimate line once near the bar |
| `web/src/screens/S04AddThing.tsx` to `S13Rates.tsx` | One file per spec screen: S04 Add thing (photo F1 on Chrome, type the label, pick a typical value), S05 Thing, S06 Hours (F3; sliders when no model), S07 Bills (photo F4 on Chrome, paste, type), S08 Split, S09 Cut list (F7), S10 Meter log (F5), S11 Bill check, S12 Note to provider (F8), S13 Rates (F6) |
| `web/src/ai/features.ts` | Feature ids are the answer schema names: `f1_label_text`, `f2_label`, `f3_hours`, `f4_bill`, `f5_meter`, `f6_rates`, `f7_cuts`, `f8_note` (their labels `up.feature_<id>` are in `shared/tables/strings.domain.en.json`). Register F1 to F8 with the spec's modes, schema ids from `shared/schemas/ai/`, prompts from `shared/prompts/`, model list keys `cloud_models_light` (F2 fallback, F7, F8) and `cloud_models_heavy` (F6). F4 is ONLY_ON_DEVICE. |
| `web/src/data/repo.ts` | Add things, bills, readings, cards (sub collections of the workspace) with revision and the journal, as the shell does for the workspace. Device only fields (`shared/tables/device_only.json`) never enter a synced record. A bill syncs with `split: null` (the live rules refuse any other split); the device works the split out again from the bill and the things with `@shared/logic`. |
| `web/src/app/route.ts` | Routes for S04 to S13 |
| `web/src/data/journal.ts`, `web/src/data/syncRemote.ts`, `web/src/data/schemas.ts` | Let the journal, its replay and the cloud read carry `things/{id}`, `bills/{id}`, `readings/{id}`, `cards/{id}` under the workspace, each checked with its schema from `shared/schemas/` before it is saved or sent (today they accept the workspace and jobs only). Keep every shell test green. |
| `web/src/logic/*.ts` | Only thin glue that calls `@shared/logic`; no arithmetic of its own |
| `web/tests/unit/*.test.ts`, `web/tests/e2e/*.spec.ts` | The tests below |
| `layout.routes.json` | Add the new routes |

## Red tests first (write these, run them, show they fail, then build)

Unit (`web/tests/unit/`):
1. `watts-home.test.ts`: the spec journey numbers on S03 and S08: 5 things, a $150.00 bill for 400 kWh, the line
   "The A/C is $61 of your $150"; no bill yet shows kWh only; a list over the bill shows the message and no
   negative slice; "Your list explains X of Y kWh".
2. `watts-label.test.ts`: S04 with a fake model: a value not on the label is blank; the 15% flag shows "check the
   label"; no model gives type and pick only; a typical value is marked "typical, not yours".
3. `watts-bill-device.test.ts`: F4 never calls the cloud (a fake cloud backend counts 0 calls), even with cloud
   on and consent given; the typed fallback works.
4. `watts-private.test.ts`: account_number, customer_name and service_address never appear in a sync payload or in
   any cloud body (read the bodies from the fake backend); a label or meter photo goes up only after a yes.
5. `watts-meter.test.ts`: a lower reading is refused on S10; the estimated bill paths on S11.
6. `watts-slots.test.ts`: S09 and S12: a model text with a digit is refused and the built in lines are shown; an
   unfilled slot blocks Copy and Share.
7. `watts-split-sync.test.ts`: a bill and its things go through a sync round trip (fake remote): the synced bill
   holds `split: null`, and a second device that pulls them shows the same split on S08 (same slices, same "$61 of
   your $150") as the first device.
8. `watts-strings.test.ts`: every new screen reads text only from the strings tables (the shell's
   `strings-only.test.ts` must cover the new files).

e2e (`web/tests/e2e/`, Playwright headless, never a window on screen):
9. `watts-journey.spec.ts`: happy path (setup, 5 things, the bill, the split line, a cut list) and bad path
   (unreadable label, no device model, offline, a list over the bill).
10. The shell's `fixed-band.spec.ts`, `reach-320.mjs` and `phone-layout.mjs` must pass with the new screens.

## Done check (from the worktree root)

```bash
npm --prefix web test
npx --prefix web tsc --noEmit -p web/tsconfig.json
npm --prefix web run build:e2e
npm --prefix web run e2e
node web/tests/e2e/reach-320.mjs
node tools/gates/layout_gate.mjs
node tools/gates/a11y_gate.mjs
node tools/gates/wiring_gate.mjs --platform web
node tools/gates/model_gate.mjs
node tools/gates/public_text_gate.mjs
```

Playwright on this PC: free memory 8 GB or more before e2e; headless only. His game does not hold these runs: set
`GAME_GUARD_ALLOW=1` for the e2e, layout and a11y commands (the guard still stops under 8 GB free).

The e2e build's fake world (the data `?fake=1` loads) holds one bill whose device only text carries the test names
`SAMPLE CUSTOMER`, `DUMMY ACCOUNT` and `SAMPLE ADDRESS`. They are the `prodGuard.markers` in `kit.gates.json`: the
release gate proves they are in the e2e build and absent from the production build.

The production build (`npm --prefix web run build`) needs `.env.production`, which the lane makes later. Do not
make it, read it or print it. The shell's own tests must stay green: they build every workspace with
`shared/fixtures/workspace_fields.sample.json` merged in. Never edit a shell test to make it pass; if one fails
for a reason that is not your code, stop and say which one in your final message.

## Must not

- Touch `android/`, `ios/`, `firebase/`, `tools/rules-test/`, `shared/` (a needed shared change: stop and write it
  in your final message; the lane makes it), or the kit copy in `web/kit/`.
- Hard code colours (the look is job 13; use the theme tokens), screen text, or any number the model wrote.
- Name any AI tool in screen text; write dashes between words in screen text.
- Commit. Leave the changes in the worktree; the lane reviews and commits.
- Start a helper agent. Do all the work yourself. Never call spawn_agent.
