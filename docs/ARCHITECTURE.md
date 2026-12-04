# Lolly architecture

Flutter Web is the primary design and verification target. Windows, Linux, and Android use the same screens and productivity engine. The browser dashboard keeps Lolly in a dedicated character stage. Windows and Linux use a separate top-level companion window. Android uses a draggable in-app companion.

## Layers

- Domain owns tasks, filtering, timer transitions, reward rules, character events, and Egyptian Arabic dialogue selection.
- The application view model queues commands, exposes the current workspace, and coordinates persistence, notifications, and audio.
- Browser persistence uses a versioned IndexedDB workspace record with a transaction per write. A Web Lock holds the current workspace while the tab is open on compatible browsers. Native persistence uses SQLite with migrations and transactional writes. Both implement the same repository interface.
- Presentation renders Flutter views and shares the character art, animation poses, and reaction state across the dashboard and companion containers.
- Conditional platform imports select browser or native storage, downloads, and audio at compile time. The desktop window channel carries only rendered frames, bounds, and user actions.

## Focus states

A period moves from ready to running and can pause or resume. Reset discards the run. Skip records a skipped run and returns to ready for the next period. Finishing records history and advances to a break after focus or to focus after a break. Every fourth completed focus selects a long break by default.

The current period stores its start, target end, and most recently saved remaining duration. While the process runs, the timer uses a monotonic clock. On reload or process restart, it derives remaining time from the saved deadline and clamps it to the last saved remaining duration. A wall-clock jump forward while the app was closed is indistinguishable from elapsed time without an external clock. Preferences and timer actions are saved immediately.

## Companion containers

The web character stays in a fixed dashboard area. Desktop window services own topmost, positioning, transparency, input, and visibility. Android first delivers an edge-docked in-app companion. A system-level Android overlay would require a user-disclosed overlay permission and a separate service lifecycle.
