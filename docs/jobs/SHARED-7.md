# Job SHARED-7: the shared/ folder of Where Watts Go (draft)

Worktree: `C:\Users\adria\projects\where-watts-go-shared-draft-job7` (branch `job7`). Write only inside `shared/`
of this worktree. Later this `shared/` folder is copied UNCHANGED into the app repo, next to the shell's own
shared files, and `npm run test:shared` must pass there too.

## Read first (read only; never edit these)

- The spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-E-POWER-BILL.md`
  (sections 3 to 6 and 9 are the job). Every product decision is there. Do not invent product behaviour.
- `docs/sources/SOURCES.md` in this worktree: the only allowed source quotes.
- Style models from a finished app (read only): `C:\Users\adria\projects\highwater-list\shared\` (schemas in
  `schemas/` and `schemas/ai/`, prompts, `logic/quoteCheck.ts`, `logic/aiChecks.ts`, `logic/fill.ts`,
  `logic/money.ts`, `logic/golden.test.ts`, `fixtures/ai/`, `fixtures/logic/`).

## File names: never use a name the shell already has

The shell owns these paths, so do NOT create them: `schemas/workspace.schema.json`, `schemas/job.schema.json`,
`schemas/enums.json`, anything in `schemas/local/`, `tables/app.json`, `tables/events.json`,
`tables/strings.en.json`, `tables/model-allowlist.json`, `rules/cloud-regions.json`, `logic/bytes.ts`,
`logic/freeTier.ts`, `logic/personalScan.ts`, `structure.test.ts`, `telemetry.test.ts`, `fixtures/sync-payloads/`,
`fixtures/local/`. Your files use these names instead:

| What | Path |
| --- | --- |
| Extra workspace fields (currency) | `schemas/workspace_fields.schema.json` |
| Records | `schemas/thing.schema.json`, `bill.schema.json`, `reading.schema.json`, `card.schema.json` |
| Domain enums | `schemas/domain_enums.json` |
| AI answer schemas | `schemas/ai/f1_label_text.schema.json` ... `f8_note.schema.json` (one per F1 to F8 of the spec) |
| Prompts | `prompts/f1_label_photo.txt` ... `prompts/f8_note.txt`; `f2_label.txt` holds the spec's F2 prompt WORD FOR WORD |
| Rules | `rules/method.json` (URL, archive URL, read date 2026-11-22, the quotes), `rules/duty.json`, `rules/typical.json` (rows each need a source; leave the rows list EMPTY with a note, since no source is read yet) |
| Strings (screens S02 to S13, every visible word of the domain) | `tables/strings.domain.en.json` |
| Events (domain events only, same shape as the shell's events table: name to allowed params) | `tables/events.domain.json` |
| Device only field list (bill picture and text, account_number, customer_name, service_address, every picture) | `tables/device_only.json` |
| Logic | `logic/watts.ts` (formula, period, split, all in rate, savings, meter, estimated bill check), `logic/labelCheck.ts` (F2 checks), `logic/billCheck.ts` (F4), `logic/meterCheck.ts` (F5), `logic/hoursMatch.ts` (F3), `logic/slots.ts` (F7 and F8: no digit check, fill slots, unfilled slot blocks export) |
| Fixtures | `fixtures/logic/*.json` (goldens), `fixtures/ai/f2_labels.json` (40 invented label texts with expected facts), `fixtures/ai/f3_lines.json` (30 typed lines), `fixtures/ai/f4_bills.json` (15 invented bills), and one good and one bad fixture for F5, F6, F7, F8 |
| Tests | `logic/*.test.ts`, `domain_structure.test.ts` (every schema compiles with ajv 2020, every fixture validates against its schema, every prompt file exists, every strings key is used or listed) |

## Rules that bind

- The model never works out a number. Code does every sum. Show money as the spec does ("$61 of your $150").
- Watts check: the label watts is within 15% of volts x amps when all 3 are there, else a "check the label" flag.
  Every value's digits must be in its quote. Ranges from the spec.
- Split: list under the bill gives an unexplained slice; list over the bill gives a message and NO negative slice.
- Duty: fridge default 33 with the source quote; others 100, source null, note "runs part of the time?".
- Meter: a reading lower than the last is refused; daily use over 200 kWh since the last reading flags "check the
  reading". Estimated bill: reading_kind estimated, or my reading differs from the bill's by more than 2%.
- F7 and F8: a model text with any digit is refused; code fills every slot; an unfilled slot blocks export.
- Private data: a test proves account_number, customer_name and service_address never appear in a cloud body
  built by the logic (make a small `cloudBody()` helper per cloud feature and test it).
- Invented data only: no real provider, brand, person, address or account number in any fixture.
- Strings: plain short words, no dashes between words, no AI tool names. Every cost line says it is an estimate,
  once, as the spec's words rule says.
- Allowed imports: node built ins, `ajv`, `ajv-formats`, `vitest`. Nothing from the shell, the kit or the web.
- Money: integer cents inside the logic; round only to show.

## Red test first

Write the golden tests first: the spec's worked example (1,350 W x 8 h x 50% = 5.4 kWh a day; 30 days = 162 kWh;
$150.00 / 400 kWh = $0.375; 162 x 0.375 = $60.75 shown as $61), each watts source, both split cases, meter refused,
both estimated bill paths, the 15% flag, a digit in F7 text refused. Run `npx vitest run` and show they fail
because the logic files do not exist. Then write the logic until they pass.

## Done check (from the worktree root)

```bash
npm install
npm run test:shared
npm run typecheck
```

Both pass. `git grep -n -I -E "[a-z] - [a-z]|—" -- shared/tables shared/prompts` prints nothing.

## Must not

- Write outside `shared/` (except `package-lock.json` from npm install).
- Commit. Leave the changes in the worktree; the lane reviews and commits.
