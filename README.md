# Where Watts Go

Where Watts Go is a starting point for apps that work on the web and on phones.
Each app starts with a workspace.

## Build it

Clone the app repository and open a terminal in the clone. The web and Android kit source is already included.

```sh
git clone <app-repository-url> where-watts-go
cd where-watts-go
npm ci
npm --prefix web ci
```

For the web build, copy `.env.example` to `.env.local` in the app root and fill in your Firebase project and App Check settings.

```sh
npm --prefix web run build
```

For Android, install JDK 17 and the Android SDK for API 37. Set `ANDROID_HOME` to the SDK location or set `sdk.dir` in `android/local.properties`.
Put your Firebase Android settings file at `configs/where-watts-go/google-services.json` in the app checkout (copy `google-services.example.json` from that folder and fill it from your Firebase project). Without it, an Android build stops with one line naming that folder.
To use a different directory, pass `-Pwherewattsgo.configs=<absolute-directory>` to Gradle.
Keep these local settings files out of Git.

```sh
cd android
sh ./gradlew :app:assembleDebug
```

On Windows, use `.\gradlew.bat :app:assembleDebug` from the `android` folder.

Run `npm run test:shared`, `npm run typecheck`, and `npm run test:rules` from the app root to check the shared code and access rules.
The access tests use the Firestore emulator and need Java 21 or newer.

## An app's own shared files

Put app text in `shared/tables/strings.domain.en.json`, app events in
`shared/tables/events.domain.json`, and app workspace fields in
`shared/schemas/workspace_fields.schema.json`.
The shell reads these files along with its own. A text key, event name, or
workspace field name can appear only once across the shell and app files.
