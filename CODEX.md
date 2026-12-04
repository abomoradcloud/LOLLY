# Working on Lolly

Use the official Google `dart-flutter@dart-flutter` Codex plugin. Run `codex plugin list` to verify it. On a fresh installation, run `codex plugin marketplace add flutter/agent-plugins` and `codex plugin add dart-flutter@dart-flutter`.

Discover the installed `SKILL.md` files and read each applicable skill before a phase. Record their use in `docs/SKILLS.md`. Check `codex mcp list` and the session tool catalog before using Dart MCP. The official server runs `dart mcp-server` and needs a Dart SDK on PATH.

Keep immutable models and time/reward rules in `lib/domain`, persistence in `lib/data`, state and commands in `lib/application`, reusable views in `lib/presentation`, and OS services in `lib/platform`. Inject repository, clock, and platform services into the view model. Use declarative paths for screens and listenable state for feature updates. Keep display ticks scoped to timer widgets.

Validate inputs before writes. Use IndexedDB transactions on Web and parameterized SQL and transactions on native targets. Report failures through a visible retryable or dismissible UI state. Preserve user data after failures. Format Dart with `dart format lib test integration_test test_driver`.

Compose small Flutter widgets using available layout constraints. Use real semantic labels and standard focusable controls. Keep character dialogue separate from animation logic. Dispatch character events after persistence, with stable IDs for timer events, and keep the character controller independent of timer commands. Use the supplied sheets and validation rules in `docs/LOLLY_ASSET_GUIDE.md`. Render on the logical sprite grid with integer scaling and disabled filtering. Respect platform reduced-motion preferences.

Develop and verify Web first. Keep its embedded stage visible and animated while idle. The Windows and Linux companions require independent OS windows through the platform channel. Android starts with a draggable in-app companion. Scope runner and CI changes to these four targets. Record platform verification only after the corresponding build and runtime checks.

Run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build web --release --no-web-resources-cdn`. Run browser integration through ChromeDriver and `flutter drive`. Add regression coverage for persisted sessions, reward idempotency, and critical task and companion flows. Update `docs/ROADMAP.md` and `docs/PLATFORM_SUPPORT.md` with actual verification results.
