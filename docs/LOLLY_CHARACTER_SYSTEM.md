# Lolly character system

Lolly uses the supplied pixel-art sheets in `assets/characters/lolly/`. The dashboard includes a responsive stage with a keyboard-focusable sprite, a dance break control, and an Arabic speech bubble. Settings provide character motion, silent dialogue, inactivity, and audio controls.

## Runtime flow

1. `Workspace` dispatches a character event after the corresponding transaction succeeds. Timer events carry the session ID, task events carry the task ID, and award events carry the badge, purchase, or focus cycle ID.
2. `LollyCharacterController` selects a loop, one-shot animation, or speech cue from the event and stable context. It tracks motion and speech lifetimes with the monotonic clock and exposes transition and completion callbacks.
3. `LollySpriteLibrary` decodes and validates each sheet once. `LollyAnimationController` translates elapsed time into a frame index. `LollySprite` repaints only on a changed frame, and stops its ticker in reduced motion, offstage, or outside the scroll viewport.
4. The existing Windows window bridge reads the same reaction and frame timeline. It sends a new bitmap when size, pose, frame, line, or palette changes.

Timer calculations and persistence stay in the focus engine. A stored warning marker and session identity prevent a threshold reaction from replaying after a restart. When a window or tab is hidden, core timer and reward writes continue. Old one-shots expire, and the active session determines the steady pose after the character returns.

## Events and dialogue

The controller reacts to focus start, the ten-minute warning, finish, pause, reset, break start and finish, task creation and completion, new badges, outfit purchases, completed focus cycles, inactivity, return, hover, and tap. Two different completed tasks within 45 seconds trigger a dance. Rebuilding the UI does not emit any of those events.

To add dialogue, edit the Egyptian Arabic variants for the event in `assets/dialogue.json`. Messages have intensity-aware cooldowns and never repeat consecutively. Arabic bubbles use right-to-left direction, expand within the stage, and expire independently of the animation. The default speech lifetime is four seconds.

To add an event, extend `CompanionEvent`, define how it maps to a pose or dialogue in `LollyCharacterController.emit`, add a dialogue pool if useful, and dispatch from the action that owns the event. Add a deterministic transition test. If persistence drives the event, pass the stable source ID and emit after the write.

## Sound and accessibility

The app synthesizes original chiptune cues. A dance starts its optional music on the same accepted transition as the animation. The default WAV length follows the dance clip, and playback stops on completion or interruption. Browser audio needs the first user gesture. The motion preference and system setting both select the first frame and remove speech-bubble motion. Silent dialogue and mute are independent.

## Verification and platform order

Flutter Web compilation and the Flutter SDK engine tests cover the shared dashboard. Browser integration remains the release gate. The Windows bridge uses the shared sprite renderer through its existing native window channel. Interactive Windows verification, a Linux window, and an Android in-app draggable overlay remain downstream. Android system overlay work is a separate milestone.
