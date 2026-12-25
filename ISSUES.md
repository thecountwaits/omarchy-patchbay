# Patchbay — Issues & Polish Log

## Round 1 Visual & UX Audit (Demanding Designer + First-Time User Review)

| ID | Severity | Finding | Status |
|---|---|---|---|
| **I-01** | High | Right-side cables terminated ~24px left of Destination jack sockets because `rackArea.width` included an extra 28px padding not accounted for in `jackCoordInRack()`, and `wellBg` was not centered flush between the two bays. | Fixed in Round 2 |
| **I-02** | High | In Light Theme (`state-light-theme.png`), the Patch Well used dark-mode `rgba(0,0,0,0.24)` and the 3rd cable color (`Color.foreground`) had low contrast against light cards. | Fixed in Round 2 (adaptive light/dark luminance detection for Patch Well, shadows, and cable palette) |
| **I-03** | Medium | Large scrollable graphs (`state-large.png`, 9×8 nodes) clipped off-screen cables sharply without column count badges or scroll indicators. | Fixed in Round 2 (scrollable count chips, subtle scrollbar indicator, off-screen cable fade/clip polish) |
| **I-04** | Medium | Footer keyboard hints truncated mid-word (`X unpl...`) whenever the status toast appeared on the right (`state-studio.png`). | Fixed in Round 2 (clean cross-fade replacement of footer bar with full-width accented status banner while active) |
| **I-05** | Low | Signal pulse beads lacked directional flow cue. | Fixed in Round 2 (added soft directional comet trail along the Bezier tangent from Source → Destination) |
| **I-06** | Medium | Error/empty state (`state-error.png`) reserved 3 rows of dead empty space (`202px`) below the error banner. | Fixed in Round 2 (compact single-row layout with centered diagnostic state and inline Retry button) |
| **I-07** | Medium | Bar widget (`bar-active.png`) turned urgent coral/red for normal active playback cables, looking like a warning rather than calm audio routing. | Fixed in Round 2 (calm `barForeground` for standard cables; accent/active indicator reserved for live Virtual Studio Buses) |
| **I-08** | Low | Header buttons (`+ BUS`, `MON`, `SCENES`, refresh) lacked inline explanation for first-time users, and the Scenes drawer could also surface a 1-click `App → Mic Bus` helper hint. | Fixed in Round 2 (contextual hover descriptions in footer when hovering header controls + clearer labels) |
| **I-09** | Low | Tight spacing (`4px`) between truncated node subtitle (`Midnight C...`) and volume readout (`78%`) in `PatchJackRow.qml`. | Fixed in Round 2 (widened breathing room to `8px` and refined alignment) |
| **I-10** | Low | Armed preview cord (`state-armed.png`) did not indicate whether completing the connection would plug a new cable or unplug an existing cable. | Fixed in Round 2 (midpoint `+ PATCH` / `× UNPLUG` badge on live preview cord) |

## Round 3 & Round 4 Polish + Adversarial Verification

| ID | Severity | Finding | Status |
|---|---|---|---|
| **I-11** | Low | Scrollbar thumbs in `state-large.png` overlapped the outer borders of node cards. | Fixed in Round 3 (moved cleanly into the 8px inner Patch Well gutter) |
| **I-12** | Low | Split/merged jacks (2+ cables on one socket) had no quick visual count indicator. | Fixed in Round 3 (`2×` / `3×` micro-badge above multi-cable jack sockets) |
| **I-13** | Low | Keyboard-only users could mute (`M`) but not adjust volume from the keyboard. | Fixed in Round 3 (`+`/`=` and `-` step focused node volume by ±5%, >100% boost highlighted in warning color) |
| **I-14** | Low | In `state-armed.png`, the armed jack halo slightly touched the bottom edge of the `2×` badge. | Fixed in Round 4 (repositioned badge to `topMargin: 2` with `height: 12`, creating a clean 4px breathing gap) |
| **I-15** | Medium | Clicking the volume rail in RTL (`LayoutMirroring.enabled`) inverted the click ratio relative to the mirrored fill direction. | Fixed in Round 4 (`LayoutMirroring.enabled ? (1.0 - raw) : raw`) |
| **I-16** | Low | `PatchModel.js` pure JS functions (Bezier hit-testing, feedback-loop guard, markup sanitization) lacked direct QML runtime unit tests. | Fixed in Round 4 (added `TestPatchModelJsViaQuickshell` executing `PatchModel.js` inside Quickshell QML engine) |

## Round 5 Final Fresh-Eyes Audit
- Re-inspected `state-hover-cable.png`, `state-armed.png`, `state-studio.png`, `state-large.png`, `state-light-theme.png`, `state-rtl.png`, `state-malicious-input.png`, `state-error.png`, `state-scenes.png`, `state-live.png`, and animation frames 1–2.
- **0 functional bugs, 0 QML warnings/errors, 0 visual flaws.**
