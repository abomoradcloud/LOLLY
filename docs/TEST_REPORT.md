# Verification report

| Check | Result |
|---|---|
| Dependency resolution | `dart pub get --offline` succeeded using the local package cache. |
| Formatting | `dart format --output=none --set-exit-if-changed lib test integration_test test_driver` passed. |
| Static analysis | The Dart SDK analysis server reported zero diagnostics across application and test sources. |
| Domain, repository, and character controller | 16 tests passed with the Dart VM and a direct `package:test` runner. Coverage includes timer deadlines and clock changes, unique rewards, asset metadata, speech cooldowns, priorities, and event de-duplication. |
| Flutter engine | 6 tests passed, covering compact and desktop dashboard layouts, task completion and rewards, real sprite decoding and missing-sheet fallback, RTL and tap interaction, reduced motion, and timer completion while the sprite is hidden. |
| Supplied sprite files | All eight sheets are 256 × 32. All 64 individual 32 × 32 frames match the corresponding sheet cells pixel for pixel. |
| Web compilation | Optimized Dart-to-JavaScript compilation completed through the Flutter SDK. A static preview was assembled using the SDK CanvasKit renderer and bundled assets. |
| Offline worker | A Node simulation passed for cached application files, offline navigation fallback, and origin scoping. Runtime service worker verification remains pending. |
| GitHub Actions | YAML structure checked locally for four independent test, build, and artifact jobs. GitHub execution is pending. |
| Flutter CLI release and test | Access denied while the tool attempted to launch `where aapt` during environment discovery. |
| Browser integration | Chromium and Edge returned access denied during startup. IndexedDB reloads, playback, and the offline install have yet to be checked in a browser. |
| Windows, Linux, Android release | Platform build and companion behavior are unverified. |

Run the standard Flutter and ChromeDriver commands in [the README](../README.md) to complete the browser verification gate. The compiled preview is locally available at `build/lolly-web-preview.zip`. The browser integration test creates and completes a task and reopens the repository to verify the persisted paused timer.
