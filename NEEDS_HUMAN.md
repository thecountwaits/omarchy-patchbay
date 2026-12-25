# Needs Human Verification

## Verified Unattended (100% Automated + Visual)
- `omarchy plugin validate` (repo root, installed `~/.config/omarchy/plugins/thecountwaits.patchbay`, and fresh clean git clone)
- Awake bar widget rendered on the live bar strip (`screenshots/bar-idle.png`, `screenshots/bar-active.png`, `screenshots/bar-bus-active.png`) with zero QML errors
- All 13 `PatchBoard.qml` states rendered at 2× Retina DPI (`state-live`, `state-studio`, `state-hover-cable`, `state-armed`, `state-armed-unplug`, `state-scenes`, `state-error`, `state-large`, `state-light-theme`, `state-rtl`, `state-malicious-input`, `anim-frame-1`, `anim-frame-2`)
- Live PipeWire integration round-trip (virtual bus creation → `pw-link` stereo patching → `pw-dump` verification → scene save/recall → cleanup)
- QML runtime unit tests for `PatchModel.js` + static Qt 6.12 & plain-text safety audit

## Pending Human Eyeball Check
1. Click the `󱡬` Patchbay icon on the live Omarchy top bar (or run `omarchy-shell thecountwaits.patchbay toggle`) to try dragging a live cable on your physical display and confirm the `KeyboardPanel` morph feels right.
