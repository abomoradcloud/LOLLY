# Lolly — Pixel Character Prototype Assets

Character direction: classic pixel-art, red outfit with gold accents.

## Contents
- `lolly_character_reference_atlas.png`: original generated 8x8 concept atlas.
- `*_spritesheet.png`: eight 32x32 frames per animation row.
- `*_NN.png`: individual normalized 32x32 frames.
- `animations.json`: frame metadata and suggested playback durations.

## Animation groups
1. idle
2. happy
3. dance
4. focus
5. annoyed
6. sleepy
7. preparing_to_leave
8. leaving_comeback

## Important production note
This is a first-pass generated prototype, not a final hand-polished game sprite pack.
The 32x32 frames are nearest-neighbor reductions from the concept atlas. Review silhouettes,
remove any artifacts, and redraw inconsistent frames before shipping. The `focus` and
`leaving_comeback` rows may need additional hand-authored frames for smoother loops.
