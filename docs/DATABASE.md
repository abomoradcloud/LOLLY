# Database design

Web uses one versioned IndexedDB workspace record. Updates read and write it in a single transaction. The record contains tasks, preferences, the active timer, immutable session history, rewards, unlocks, and daily statistics. Its export includes the record format and version.

## Native SQLite

SQLite writes are parameterized and transactional. Store UTC timestamps as milliseconds since the epoch. Local-day statistics use a local-date key computed when an event occurs.

| Table | Purpose |
|---|---|
| `tasks` | Current task attributes, completion dates and attributed duration |
| `pomodoro_sessions` | Immutable completed and skipped periods, with optional task association |
| `user_settings` | Singleton preferences |
| `active_timer` | Singleton persisted timer and warning marker |
| `user_rewards` | Idempotent reward ledger with stable source keys |
| `achievements` | Earned badges and acquisition date |
| `character_unlocks` | Owned palettes and moves |
| `daily_statistics` | Daily completion, focus and break totals |

Deleting a task preserves session history. Task references use `ON DELETE SET NULL`. Reward entries retain their source key so reopening and completing the same task cannot farm rewards. Export data as a versioned JSON document. Live SQLite backups must account for the journal.
