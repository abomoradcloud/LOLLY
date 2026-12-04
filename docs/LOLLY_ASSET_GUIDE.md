# Lolly sprite assets

All expected supplied assets were found. The reference atlas is 1254 × 1254. Each of the eight runtime sheets is 256 × 32 and contains eight transparent 32 × 32 cells in left-to-right order. Inspection compared all 64 individual PNGs with their sheet cells pixel for pixel. The reference atlas and individual frames remain source material. Runtime bundles include the eight sheets and `animations.json`.

The supplied frames are prototype poses with varying silhouettes. The renderer preserves their authored alpha and aspect ratio. It draws each frame with nearest-neighbor sampling and integer scale when space allows. The original red and gold outfit is the default. The stored legacy key is `turquoise`. The existing Rose and Sunset options create cached garment recolors from the same sprites.

## Replace or add a sheet

1. Export a horizontal PNG row with transparent background and one consistent cell size across the pack. Use the same logical origin and feet baseline for every frame.
2. Update `assets/characters/lolly/animations.json`. Provide the filename, frame count, logical cell size, and positive frame duration in milliseconds. For a new filename, also update `pubspec.yaml`.
3. Point the pose’s source at the sheet key in `lib/domain/lolly_animation.dart`. The default uses each cell from left to right. Use `order` for a subset or a bespoke sequence. `loop`, `cycles`, and `frameMs` control playback.
4. If adding a new state, add a pose, a transition in the controller, and a display label in the sprite presentation. Add the corresponding asset and state tests.
5. Run `flutter test test/unit/personality_test.dart test/character_sprite_test.dart`.

Waiting uses selected idle cells. Celebration uses dance cells in a separate sequence and drawn confetti. Leaving uses cells 0–3 of `leaving_comeback`, and comeback uses cells 4–7.

A missing or invalid sheet falls back to the original idle image when available. If the manifest cannot load or no idle image is available, the app keeps productivity controls functional and displays an unavailable message in the stage. For troubleshooting, look for the asset path in debug logs.

Regenerate the PWA icons with `python tool/generate_web_icons.py` if you replace the cover frame `idle_00.png`.
