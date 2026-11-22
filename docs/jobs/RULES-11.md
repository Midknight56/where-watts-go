# Job RULES-11: Where Watts Go Firestore rules and rules tests

Worktree: `C:\Users\adria\projects\where-watts-go-rules11` (branch `rules11`) of the repo
`C:\Users\adria\projects\where-watts-go`. Write only `firebase/firestore.rules`, `firebase/firestore.indexes.json`,
`tools/rules-test/*` and `tools/rules-parity.test.ts`. The web and Android workers run at the same time: never
touch `web/`, `android/`, `shared/`.

## Read first (read only)

- Spec: `C:\Users\adria\projects\shipatonv2-fb-lead\docs\contest-plans-2026-11-16\firebase-buildhybridai-2026\SPEC-E-POWER-BILL.md`
  section 4 (data).
- `shared/schemas/workspace_fields.schema.json`, `thing.schema.json`, `bill.schema.json`, `reading.schema.json`,
  `card.schema.json`, `shared/schemas/domain_enums.json`, `shared/tables/device_only.json`.
- The shell's rules in this repo (`firebase/firestore.rules`): helpers `owner`, `writer`, `stepped`, `keysExact`,
  the `deletion` marker, the workspace and `jobs` paths, the catch all deny. Keep all of them.
- Model, read only: `C:\Users\adria\projects\highwater-list\firebase\firestore.rules` and
  `C:\Users\adria\projects\highwater-list\tools\rules-test\rules.test.ts` (sub collections with field checks).

## What the rules must do

- `users/{uid}/workspaces/{wsId}`: the shell's fields plus `currency` (from `workspace_fields.schema.json`).
- Sub collections `things`, `bills`, `readings`, `cards` (and the shell's `jobs`): owner only, writer checks
  (no deletion marker), exact keys per schema MINUS the fields in `shared/tables/device_only.json` (so
  `photo_local_id` never syncs), enums from `domain_enums.json`, ranges from the schemas (watts 0.1 to 20,000,
  hours 0 to 24, duty 1 to 100), id equals the document id. The sub record schemas have no revision field, so no
  revision check on them (the workspace keeps the shell's). If a schema and the spec disagree, the schema wins and
  you say so in your final message.
- A bill document can never hold `account_number`, `customer_name`, `service_address` or any picture field: the
  exact keys rule refuses them, and a test proves it.
- `bills.split` is code only output: allowed in the shape of the schema, nothing else.
- Everything else is denied.

## Red tests first (write these, run them, show they fail on the shell rules, then write the rules)

In `tools/rules-test/rules.test.ts`:
1. Owner can create, read, update and delete each of things, bills, readings, cards.
2. A stranger and a signed out user are refused on every path.
3. A bill with `account_number`, `customer_name` or `service_address` is refused; a thing with a `photo_local_id`
   field is refused (device only).
4. Out of range values are refused (watts 0 and 20,001; hours 25; duty 0 and 101; a reading below 0).
5. Writes are refused while the deletion marker exists.
6. An unknown sub collection is refused.
7. Every test above FAILS when run against `tools/rules-test/allow-all.rules` (the run script must prove this, as the
   shell's does).

`tools/rules-parity.test.ts`: every field and enum in the 5 schemas, minus the device only fields, appears in the
rules, and no device only field does.

## Done check (from the worktree root)

```bash
npm install
npm run test:rules
npm run test:shared
```

`test:rules` needs Java 21 for the Firestore emulator: set `JAVA_HOME=C:\Users\adria\Tools\jdk21\jdk-21.0.13.0.2+1`
for that command only. Emulator ports from `firebase.json` (auth 9101, firestore 8081). Stop the emulator by its
process id when done and show the ports are closed.

## Must not

- Touch `web/`, `android/`, `ios/`, `shared/` (a needed shared change: say it in your final message).
- Deploy anything. The lane deploys the rules and reads them back.
- Commit. Leave the changes in the worktree; the lane reviews and commits.
- Start a helper agent. Do all the work yourself. Never call spawn_agent.
