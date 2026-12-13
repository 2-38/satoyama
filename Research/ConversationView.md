# Two people in a moving street

The camera uses six points on the pair (face, upper body and hand for each)
and the same road clock as the renderer. It tests upright pedestrians and the
body and cabin of passing cars. A head in the background carries a smaller
penalty. A close shot of someone in a straw hat favours a lower lens. Before
a meeting, the view widens with the distance between the two people. Paths
and conversation decisions are unchanged.

## Camera regression

Use `python3 Research/ConversationView.py --help` for the paired runs.
`--flat-focus` disables the extra framing and traffic costs only in a test
process. `--lens-only` runs the same camera steps as the 30 fps film without
rendering. A study replay never starts another inference. The four existing
invitations start at ticks 2565, 7331, 2530 and 2543. They include an older
save without the extra confirmation line, a busy street and meetings at 16,
17 and 18. Check each saved world against a full replay before comparing.
The between-scenes wait advances at 16× in both versions.

| View | Phase | Frames | Edge | Outside | Person | Car | Background / steady |
|---|---|---:|---:|---:|---:|---:|---:|
| 16∶9 | Invite | 792 | 4 → 4 | 4 → 4 | 11 → 13 | 53 → 0 | 223 → 0 / 632 |
| 16∶9 | Approach | 1052 | 169 → 0 | 130 → 0 | 0 → 0 | 0 → 0 | 0 → 28 / 892 |
| 16∶9 | Walk | 810 | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 10 / 650 |
| 900×1200 pt | Invite | 792 | 735 → 10 | 425 → 9 | 11 → 13 | 53 → 0 | 223 → 0 / 632 |
| 900×1200 pt | Approach | 1052 | 182 → 8 | 130 → 1 | 0 → 0 | 0 → 0 | 0 → 0 / 892 |
| 900×1200 pt | Walk | 810 | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 | 0 → 0 / 650 |

- Edge means a face centre beyond 0.87 in either normalised screen axis,
  including outside (at or beyond 1). Person counts frames with a bystander
  in front of either face. Car counts frames with any of the six points
  behind a vehicle. All six-point checks include the transition.
- Background counts frames with a projected head proximity score above 0.43
  after discarding the first 40 frames of each shot. These thresholds are
  diagnostic. The measurements cover neither actual pixel occlusion nor
  obstructions by HUD elements, hats and scenery.
- The 13 affected frames of the new standard invitation are frames 74–86
  of the busy street clip, while the camera moves in. Background overlaps
  increased on the approach and walk. The new framing keeps both faces in
  view there. Using Reduce Motion in the test process at 16∶9 left seven
  outside frames on entry and zero in the approach and walk.
- A separate running game test used an isolated model cache and blocked
  network access. The app at 3840×2160 used both Gemma 4 E4B lines, recorded
  the decision in 2.47 s and ended the walk at tick 3345. Full replay
  matched. GPU completion (253 completions sampled in this short test) was
  60.24 fps. Completion interval p95 was 26.61 ms. Presentation timestamps
  were unavailable.
