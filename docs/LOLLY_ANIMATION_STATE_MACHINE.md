# Lolly animation state machine

The controller tracks a steady state for the current activity and a temporary animation over it. Finishing a one-shot returns to the latest steady state. Durable timer events can update that steady state under a protected animation.

| State | Playback | Default timing | Entry or return |
|---|---|---|---|
| IDLE | Loop | 8 × 220 ms | New workspace or ready after a break |
| HAPPY | One-shot | 8 × 140 ms | Task completion, break start or break finish, then steady state |
| DANCE | One-shot | 2 × 8 × 140 ms | Dance break, a tap reaction, or two tasks close together |
| CELEBRATE | Protected one-shot | 2 × 8 × 140 ms | Badge, purchase, or focus cycle, with pixel confetti |
| FOCUS | Loop | 8 × 220 ms | Focus start, resume, or recovery |
| WAITING | Loop | 4 × 350 ms | Paused session, active break, or after departure |
| PREPARING_TO_LEAVE | One-shot | 8 × 220 ms | Persisted ten-minute warning, then focus |
| LEAVING | Protected one-shot | 4 × 140 ms | Focus finish with departures enabled, then waiting |
| ANNOYED | One-shot | 8 × 220 ms | Inactivity with work pending or a playful tap |
| SLEEPY | Loop | 8 × 220 ms | Configured inactivity threshold while ready |
| COMEBACK | One-shot | 4 × 140 ms | Return after inactivity or reveal while idle, then idle |

`LollyAnimations.defaults` defines playback order, cycles, overrides, protection, and priority. The supplied manifest supplies default frame timing. Priorities are celebration 100, leaving 90, dance 60, comeback 55, warning 50, happy 40, and annoyed 30. Protected reactions delay other eligible one-shots. Waiting awards can follow a task acknowledgement. A new timer phase clears obsolete pending timer reactions. A long suspension discards stale queued reactions.

Timer runs that begin with ten minutes or less skip the warning. When departures are disabled, timer completion still records history and selects the next period. Reopening a paused or active session reconstructs the steady state from persisted timer data.

To adjust duration, edit `frame_duration_ms` in the sheet manifest, or use a pose-specific `frameMs` and `cycles` in the playback map. To prioritize a new animation, configure its integer priority and whether higher-priority reactions may interrupt it. A manifest file edit does not change timer durations.

Run `flutter test test/unit/personality_test.dart test/character_event_test.dart`. The suite supplies explicit elapsed times and verifies de-duplication, priorities, deadline completion, background progression, and correct steady state recovery.
