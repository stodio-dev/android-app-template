# קוביות חץ (Arrow Cubes)

A 3D puzzle game for Android: each level is a structure of cubes, every cube has an arrow, and a tapped cube slides
out along its arrow only when nothing is in its way. Clear the structure; later levels add move limits, ice (two
taps), stones (fixed) and locks that open after the gold cubes leave. Made from the android-app-template: Claude edits
it from a cloud session, GitHub Actions builds the APK, the phone installs it from a fixed link.

- `core/` (tested by `core-tests`): `Board` (grid, way-out checks, voxel raycast), `Shapes` (19 structures),
  `LevelGen` (solvable by construction: it plays the level forward while assigning arrows), `Levels` (600 levels from
  their number), `Game` (tap rules, stars), `Catalog` (skins, backgrounds, prices), `Mesh` (block faces as floats).
- App: OpenGL ES 2.0 in `CubeRenderer` (static batch + animated blocks, picking), `GameView` (touch), `Atlas` (face
  textures per skin), `Shaders`; screens `MainActivity`, `GameActivity`, `LevelsActivity`, `ShopActivity`.
- Before pushing a renderer or shader change: `bash tools/gl-preview/run.sh <level>` renders it with the real shaders
  in headless WebGL and prints the GLSL compiler's error if there is one.

- The user writes Hebrew: answer in Hebrew. The app's UI text is Hebrew (RTL): `setLayoutDirection(RTL)` on the
  root views, `android:supportsRtl="true"`.
- Framework APIs only (no AndroidX, no dependencies). Java 8 source level, and no lambdas or method references:
  anonymous classes. Keep it that way unless the user asks: it keeps cloud builds fast and stable.
- `app/src/main/java/<package>/core` must not import `android.*`, so `core-tests` runs on a plain JDK. Put logic
  there (parsing, calculations, formats, network protocols) and test it; keep the screens thin.
- `App.log(...)` writes to an in-memory log; the main screen's "שיתוף יומן תקלות" shares it with the last crash
  report. Log what helps debugging a phone you cannot reach; never log keys or personal data.
- Keys the user enters (API keys and the like) go in the app's private preferences (`App.prefs`), never in the code.

## Lessons log (the template repo is the source)
- The lessons log (build errors and work methods from every app made from this template, in Hebrew) lives in the
  template repo, https://github.com/stodio-dev/android-app-template: `docs/lessons/LESSONS.md` (index and entries) and
  `docs/lessons/RULES.md` (format and rules), plus `docs/lessons/RECIPES.md`: know-how by kind of app (games,
  apps for older users, images, content, network, technical drawings), patterns that worked in real apps (RULES §9). An app finds the template in `template.repo` in gradle.properties, next
  to `template.date` (when the app was made); an older app without them uses `stodio-dev/android-app-template`.
  This repo's own `docs/lessons/` is only a read-only snapshot (its README says from when). If this repo is the
  template itself (`app.id=com.stodio.app`), the log here is the source.
- Reading: at the start of a task, attach the template to the session with `add_repo` (`access: "push"`; the user may
  be asked to approve), clone it into a folder outside this repo, and read the index of its LESSONS.md. When a build,
  workflow or command fails, search the log there for words from the error before trying fixes. If the template cannot
  be attached, read the local snapshot instead.
- Recipes: when a task builds a new app or screen, read the category table at the top of RECIPES.md and the recipes
  of the kinds the app belongs to (a game, an app for an older user...) before planning. Check each recipe's audience
  field (`קהל`): some were decided for an older user with memory problems and do not fit a regular app. After a
  pattern worked in a real app and would help another app of that kind, add or update a recipe there (RULES §9).
  If the app's kind has no category in the table, open one at the end of the task with its first recipes: a row in
  the category table, a `## <CATEGORY>` section, and its name in RULES §9, in the same commit.
- Writing: after solving a problem that took more than one try, or finding a method that saves builds or time, add an
  entry or update the existing one in the template's log, following RULES.md: search first, never duplicate, the exact
  error line, no secrets. A failure nobody could explain gets an open entry (RULES §2), not silence. Run
  `git pull --rebase` in the template clone right before editing and push right after. From an app session touch only
  `docs/lessons/` in the template; a fix to its code, scripts or workflow is for the user to ask for.
- An entry only this app needs goes in `docs/lessons/APP.md` here (same format, IDs `APP-001`...). If the template
  cannot be attached, write the entry in full to `docs/lessons/PENDING.md` here and tell the user; a later session
  that can attach the template moves it there and deletes it from PENDING.md. Never write in the snapshot files.
- At the end of every task, tell the user which entries were added or updated, by ID, and where each was written
  (template, APP.md or PENDING.md).

## Cloud sessions (Claude Code on the web, from the phone)
- There is no Android SDK there, so `gradlew assembleDebug` fails; do not try. Run `bash core-tests/run.sh`
  (plain JDK) before pushing, and read the code you changed carefully: compile errors only show up in Actions.
  To catch them earlier, compile the sources against an Android framework jar with a stub `R` class: the commands
  are in the lessons log, BUILD-001.
- Push straight to `main` unless the user asks for a branch. `.github/workflows/build.yml` then runs the core
  tests, builds the debug APK and replaces the `latest` release:
  `https://github.com/<owner>/<repo>/releases/download/latest/<app.apk>.apk` (`app.apk` in gradle.properties).
  Watch the run (`gh api repos/<owner>/<repo>/actions/runs?head_sha=...`) and tell the user when the APK is there.
  A push that changes only `docs/**` or `*.md` files starts no run (`paths-ignore`): do not wait for one.
- The workflow needs the `DEBUG_KEYSTORE_B64` secret: the user's shared debug key (alias androiddebugkey, passwords
  android), base64. `app.signer` in gradle.properties is its certificate SHA-256, checked after the build, so every
  build installs over the last. Never commit a keystore (.gitignore blocks them). A session cannot set secrets:
  ask the user to add it under Settings > Secrets and variables > Actions.
- Do not create tags; the workflow makes the release itself.
- `versionCode` is the commit count (`app/build.gradle`), so never rewrite history on `main`.
- No adb from the cloud: ask the user for screen recordings, or for the log (the share-log button).

## Starting a new app from the template
1. The user: "Use this template" on GitHub (https://github.com/stodio-dev/android-app-template/generate, private
   repo), then gives the repo to the session.
2. `bash tools/new-app.sh "<name on the phone>" com.stodio.<app> <ApkName>`: renames the package everywhere and
   sets the name, package id and APK name, and records `template.repo` and `template.date` in gradle.properties.
   Replace the icon (`res/mipmap-*/ic_launcher.png`) when the app has one.
3. The user adds the `DEBUG_KEYSTORE_B64` secret to the new repo: the shared key, whose certificate is `app.signer`.
   It changed on 2026-11-23; an app with an earlier `template.date` (or none) keeps its own older key and signer.
4. Rewrite this file's first paragraph for the new app, build the first screen, push, send the link.
