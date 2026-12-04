# Platform support

| Target | Dashboard and storage | Companion | Verification |
|---|---|---|---|
| Flutter Web | Primary target. Shared Flutter views, IndexedDB, and Web Audio | Embedded animated character stage | Optimized SDK JavaScript compilation passed. Standard release build and browser flow pending. |
| Windows | Shared views and native SQLite source | Independent Win32 layered window source | Release build and interactive window tests pending. |
| Linux | Shared views and SQLite source for Linux | GTK window pending | Release build and interactive window tests pending. |
| Android | Runner and shared views present. The native SQLite channel needs implementation. | In-app draggable companion pending | APK and device verification pending. |

Chromium and Edge could not launch a test page on the development host because browser subprocess IPC returned access denied. The Flutter CLI also failed during SDK discovery when launching `where aapt`. The web integration test is configured in CI and can run on a host with Flutter and ChromeDriver.

Web data belongs to the current browser origin and profile. An open workspace tab holds a Web Lock when supported. Browser alerts work while an open page can process the timer. The Android system overlay is a separate milestone with its own permission and service design.
