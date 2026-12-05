# Official Flutter and Dart skills

`codex plugin list` confirmed Google’s official `dart-flutter@dart-flutter` plugin at 1.0.8. The installed manifest points to `https://github.com/flutter/agent-plugins` and configures `dart mcp-server`. The session tool catalog does not expose its tools. Flutter 3.50.1 and Dart 3.14.0 were located under `C:\flutter`.

| Phase | Installed skill | Application |
|---|---|---|
| Planning and foundation | `flutter-apply-architecture-best-practices` | Immutable domain data, repositories, injected view model, and lean views |
| Foundation | `flutter-setup-declarative-routing` | Router with stable paths and a shared navigation shell |
| Database and assets | `flutter-implement-json-serialization`, `dart-use-path-package` | Typed mapping for serialized records and OS-native path handling |
| UI and accessibility | `flutter-build-responsive-layout` | Constraint-based layout, keyboard controls and scrollable compact views |
| Character animation | `flutter-build-responsive-layout` | Keep the sprite inside bounded layouts. The plugin has no dedicated sprite animation skill |
| Desktop | `flutter-build-responsive-layout` | Support resizable windows. The plugin has no dedicated desktop window skill |
| Testing | `dart-add-unit-test`, `flutter-add-widget-test`, `flutter-add-integration-test` | Domain tests, widget interactions, and a device integration flow |
| Diagnostics | `dart-run-static-analysis` | Analyze and fix actionable diagnostics |

Other installed skills discovered include `dart-collect-coverage`, `dart-fix-runtime-errors`, `dart-generate-test-mocks`, `dart-migrate-to-checks-package`, `dart-resolve-package-conflicts`, `dart-setup-ffi-assets`, `dart-use-doc-examples`, `dart-use-ffigen`, `dart-use-pattern-matching`, `dart-use-primary-constructors`, `dart-write-documentation`, `dart-build-cli-app`, `flutter-add-widget-preview`, `flutter-fix-layout-issues`, `flutter-setup-localization`, and `flutter-use-http-package`.

For the Web-first milestone, architecture guidance informed the conditional adapters and injected repository. Responsive layout guidance informed the compact and desktop widget coverage. The testing skills informed the Dart tests, Flutter widget tests, and ChromeDriver integration flow. The analysis skill informed a diagnostics pass through the Dart SDK analysis server. The configured Dart MCP server could not start because its package registry was unreachable.

For the character system, the architecture and serialization skills informed the split between manifest decoding, the event and playback controllers, and the cached Flutter renderer. The responsive layout, unit test, widget test, and analysis skills were applied to the stage and its regression coverage. Verification used the SDK analysis server and test engine.

The focus companion implementation plan uses Superpowers' `writing-plans` for file-level tasks and platform acceptance checks. The Flutter architecture skill informed reuse of the existing workspace, repositories, character state, and native adapters. [Implementation plan](superpowers/plans/2026-08-31-lolly-focus-companion.md)
