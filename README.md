# لولي · Lolly

Lolly is an offline-first Flutter productivity companion with an Egyptian Arabic personality and original arcade-style pixel animation. Capture tasks, run focus and break periods, and earn rewards for steady progress.

Flutter Web is the primary development target. Windows, Linux, and Android use the shared dashboard. See [platform verification](docs/PLATFORM_SUPPORT.md), the [roadmap](docs/ROADMAP.md), and the [test report](docs/TEST_REPORT.md) for current results.

## Run from source

Install Flutter 3.50.1 and put its bin directory on PATH.

```sh
flutter doctor -v
flutter pub get
flutter run -d chrome
```

The browser stores your workspace in IndexedDB. Keep the origin and browser profile consistent, and use **Settings → Export workspace** for a JSON copy. Web Locks allow one workspace tab at a time on browsers that expose that API. The offline shell, fonts, dialogue, and renderer are served from the app’s origin.

## Verify

```sh
dart format --output=none --set-exit-if-changed lib test integration_test test_driver
flutter analyze
flutter test
```

Start `chromedriver --port=4444` in a separate terminal and run the browser integration test.

```sh
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/workspace_flow_test.dart -d web-server --headless
```

## Build and install

| Target | Command | Output |
|---|---|---|
| Web | `flutter build web --release --no-web-resources-cdn` | Serve `build/web` over HTTPS or through localhost |
| Windows | `flutter build windows --release` | Run `lolly.exe` from the complete release directory |
| Linux | `flutter build linux --release` | Extract and run `lolly` inside the bundle |
| Android | `flutter build apk --release` | Install `build/app/outputs/flutter-apk/app-release.apk` with `adb install` |

Windows uses Visual Studio with Desktop development with C++. Linux uses Clang, CMake, Ninja, pkg-config, GTK 3 development headers, and SQLite at runtime. Android uses SDK Platform 36, Android platform tools, and a compatible JDK such as Temurin 21. The current Android runner uses debug signing for local builds.

The [GitHub Actions workflow](.github/workflows/build.yml) runs a job per target on pushes and pull requests. Download each completed job’s archive from its workflow run under **Artifacts**.

## Troubleshooting

- Serve web builds from a static HTTP server. A local preview can use `python -m http.server 8080 --bind 127.0.0.1` from the extracted archive directory.
- Browser audio starts after a click, tap, or key press. Enable alerts from Settings and grant permission in the browser. Browser notifications require the app to be open.
- If the workspace is locked by another tab, close it and select **Try again**. Export before clearing browser site data.
- For SDK or host errors, run `flutter doctor -v` in a terminal where Flutter can launch subprocesses.

## Replace assets

Update the supplied 32 × 32 sheets and manifest in `assets/characters/lolly`. [Character system](docs/LOLLY_CHARACTER_SYSTEM.md) · [Asset replacement guide](docs/LOLLY_ASSET_GUIDE.md)
