# Where Watts Go

Where Watts Go is a starting point for apps that work on the web and on phones.
Each app starts with a workspace.

Run `node tools/fill-kit.mjs` to bring in the shared kit, then run `npm install`.
Run `npm run test:shared`, `npm run typecheck`, and `npm run test:rules` to check the shared code and access rules.
The access tests use the Firestore emulator and need Java 21 or newer.

## An app's own shared files

Put app text in `shared/tables/strings.domain.en.json`, app events in
`shared/tables/events.domain.json`, and app workspace fields in
`shared/schemas/workspace_fields.schema.json`.
The shell reads these files along with its own. A text key, event name, or
workspace field name can appear only once across the shell and app files.
