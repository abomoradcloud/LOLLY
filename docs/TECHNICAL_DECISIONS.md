# Technical decisions

- Flutter 3.50.1 and Dart 3.14.0 are the project SDKs. The app uses the official Material UI package, Flutter’s Router, and a listenable view model with injected repositories and clocks.
- Browser platform APIs use the Dart team's `package:web` bindings and Dart JS interop. Conditional imports keep SQLite FFI and filesystem APIs out of the web compilation.
- The web repository stores a versioned workspace record in IndexedDB with atomic writes and checks for newer data formats. Web Locks reserve the active workspace to one browser tab when available. Native targets retain their SQLite repository boundary and schema.
- The app ships original pixel character art, Egyptian Arabic dialogue, chiptune motifs, and locally served renderer resources. The service worker caches same-origin application files after loading.
- Windows companion source uses a Win32 layered topmost window and a method channel to the main Flutter engine. Linux companion work targets a separate native GTK window after the web gate.
- The CI setup uses the community `subosito/flutter-action@v2` to install the pinned stable Flutter SDK. The upstream action README could not be retrieved through the development host’s proxy. The workflow is pending validation in GitHub Actions.
