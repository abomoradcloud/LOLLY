# Lolly roadmap

| Order | Milestone | Status |
|---|---|---|
| 0 | SDK, plugin, and skills | Flutter 3.50.1, Dart 3.14.0, and the official Dart and Flutter plugin 1.0.8 identified. |
| 1 | Web scaffold and responsive dashboard | Full-page dashboard with desktop and compact navigation, a focus panel, tasks, daily stats, and settings implemented. |
| 2 | Web Lolly character stage | Supplied sprite pack wired into all eleven states. The shared controller handles priorities, completion, contextual interactions, Arabic dialogue, dance audio, and reduced motion. |
| 3 | Web tasks and Pomodoro | IndexedDB adapter, task commands, and deadline-based timer with persisted warning marker implemented. Domain and repository regression tests passed. |
| 4 | Web rewards, audio and settings | Reward ledger, achievements, outfits, browser audio, settings, and JSON export implemented. Browser API behavior awaits integration verification. |
| 5 | Web release verification | Optimized SDK JavaScript compilation passed. The Flutter CLI build and browser integration test are blocked on this host. |
| 6 | Windows floating companion | Prior Win32 source is present. Companion verification and remaining behavior changes follow the web gate. |
| 7 | Linux floating companion | Runner exists. A GTK companion window and runtime verification follow Windows. |
| 8 | Android companion | Runner exists. Native storage service and an in-app draggable companion remain pending. System overlay is a separate milestone. |
| 9 | CI and delivery | Four platform jobs build and upload workflow artifacts. A version-tag push or GitHub Release publication packages and attaches the same four builds. A GitHub release run is pending. |

Update this table as each target is implemented and verified. Record platform build and runtime evidence in [Platform support](PLATFORM_SUPPORT.md).
