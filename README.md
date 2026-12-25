# Patchbay for Omarchy Linux

> **A tactile, theme-native PipeWire modular audio patchbay right inside your Omarchy bar — pull glowing patch cables between apps, mics, speakers, and 1-click virtual buses.**

![Patchbay Studio Rack (Dark Theme)](preview.png)

## Why Patchbay Exists
macOS users pay \$99 for Rogue Amoeba's *Loopback* just to route one app's audio into another app or split outputs. Linux ships **PipeWire** natively inside Omarchy — every app stream, microphone, speaker, and virtual bus is already a patchable audio node — yet the only visual patchbays (`qpwgraph`, `Helvum`) live in un-themed standalone windows drowning in mono `FL`/`FR` wire spaghetti.

**Patchbay** brings a Dieter Rams / Teenage Engineering–inspired modular patchbay straight into `omarchy-shell`:
- **Stereo-bundled catenary patch cables** rendered live on a high-DPI QtQuick `Canvas` inside a recessed dot-matrix Patch Well — with grounded shadows, `2×`/`3×` split/merge jack badges, and directional signal pulse comets on active `running` streams.
- **Drag, click, or keyboard-only patching** backed by real `pw-link` stereo/mono port pairing (and automatic feedback-loop protection).
- **1-Click Virtual Audio Buses (`+ BUS` / `V`)** via `pactl load-module module-null-sink` — spawn a virtual stereo bus to merge apps or route browser/music audio straight into a call microphone, with a one-click `×` teardown button on Patchbay-owned buses.
- **Patch Scenes (`SCENES` / `S`)** — save and recall your virtual buses and cable layouts locally (`~/.local/state/omarchy/patchbay/scenes.json`).
- **Live Omarchy Theme & Language Integration** — 100% `Commons.Color.*` tokens (automatically adapts to dark & light themes), `Commons.Translations` (`i18n/en.json`), RTL mirroring, Reduce Motion (`Style.duration()`), and **zero timers or background processes while closed**.

| Light Theme | Armed Patch Preview | Cable Hover Unplug |
|---|---|---|
| ![Light Theme](screenshots/state-light-theme.png) | ![Armed Patch](screenshots/state-armed.png) | ![Hover Unplug](screenshots/state-hover-cable.png) |

---

## Installation

### From GitHub (Recommended)
```bash
omarchy plugin add https://github.com/thecountwaits/omarchy-patchbay --enable
```

### From a Local Checkout
```bash
./install.sh
omarchy plugin enable thecountwaits.patchbay
omarchy bar put thecountwaits.patchbay --section right
```

### Optional Hyprland Hotkey (via native `ShellIpc`)
```ini
bind = SUPER SHIFT, P, exec, omarchy-shell thecountwaits.patchbay toggle
```

## Removal
```bash
omarchy bar remove thecountwaits.patchbay
omarchy plugin remove thecountwaits.patchbay
```
Saved Patch Scenes (optional) live in `~/.local/state/omarchy/patchbay/scenes.json` and can be deleted manually at any time. Patchbay never modifies `~/.config/omarchy/shell.json` or system PipeWire configuration files on its own.

## Dependencies & License
- **Dependencies:** Zero external packages — uses only Python 3 stdlib plus stock Omarchy/PipeWire CLI tools (`pw-dump`, `pw-link`, `wpctl`, `pactl`).
- **License:** [MIT](LICENSE)

---

## How to Use

| Action | Mouse | Keyboard |
|---|---|---|
| Open / Close Patchbay | Left-click `󱡬` in bar | Bound hotkey / `Esc` |
| Patch a cable | Drag from any Source jack to any Destination jack (or click one, then click the other) | `↑/↓` (`j/k`) select, `Space`/`Enter` arm → `←/→` (`h/l`) or `Tab` switch bay → `Space`/`Enter` patch |
| Unplug a cable | Hover a cable in the Patch Well and click its `×` pill (or re-patch the same pair) | `X` or `Delete` on focused jack |
| Mute / Unmute node | Click the node's icon (or right-click the card) | `M` |
| Adjust volume | Scroll wheel on card, or click/drag the level rail | `+` / `-` (±5% steps; >100% boost highlighted amber) |
| Spawn Virtual Bus | Click `+ BUS` in header | `V` |
| Show HW Output Monitors | Toggle `MON` in header | — |
| Save / Recall Scenes | Click `SCENES` in header | `S` |
| Refresh Graph | Click `󰑐` (or right-click bar icon) | `R` |

---

## Testing & Verification

Run the automated test suite (Python unit tests, live PipeWire virtual-bus/link/scene round-trip, `omarchy plugin validate`, static QML Qt 6.12 & plain-text safety audit, and QML runtime tests for `PatchModel.js`):
```bash
python3 tests/test_patchbay.py
```

Render all 13 visual QA states offscreen at 2× Retina DPI (dark, light, armed, unplug, hover-cable, scenes, error, large scrollable graph, RTL mirroring, malicious markup injection, and animation frames):
```bash
python3 tests/render_states.py
```

Preview the bar widget directly with Omarchy's official look harness (when display is awake):
```bash
omarchy agent look plugin .
omarchy agent look plugin . --set activeCableCount=4 virtualBusCount=1
```

---

## Honest View: Strengths & Weaknesses

### Strengths
- **Genuinely unique on Omarchy:** No visual PipeWire cable patchbay existed on `plugins.omarchy.org` (6,138 plugins audited in `UNIQUENESS.md`).
- **Zero idle overhead:** No timers or subprocesses run while the panel is closed; reads PipeWire cleanly via `pw-dump` without touching unstable unbound `PwNode.properties`.
- **Keyboard-first AND tactile:** Dragging physical catenary cables feels immediately joyful, while `PanelKeyCatcher` lets tiling-WM users wire an entire studio without leaving home row.
- **Safe by construction:** Strict `Text.PlainText` everywhere, sanitized node names/tooltips, argv-only subprocess invocation, and `remove-bus` refuses to unload any PipeWire module not prefixed with `patchbay_bus_`.

### Weaknesses & Known Limits
- **Live audio peak metering is state-based, not FFT RMS:** Signal pulse comets animate based on PipeWire's live node `running` state rather than opening a persistent PCM capture tap per node (chosen deliberately to keep CPU overhead near zero and avoid showing Patchbay itself as a fake recording client in PipeWire!).
- **WirePlumber auto-relinking on transient streams:** When a browser tab closes and reopens a brand-new PipeWire stream, WirePlumber routes it to the default sink until you re-apply your saved Patch Scene (1 click in `SCENES`).
- **On-screen live bar panel check pending display wake:** See [NEEDS_HUMAN.md](NEEDS_HUMAN.md) — the laptop display entered idle DPMS midway through visual QA, so live on-screen clicking of `KeyboardPanel` inside the running bar should be sanity-checked once the screen wakes.

---

## Project Documentation
- [UNIQUENESS.md](UNIQUENESS.md) — 35 raw ideas, 6-idea shortlist, 10+ uniqueness searches, and why Patchbay won
- [DESIGN.md](DESIGN.md) — Design brief, typography/color/motion spec, and comparison of 3 rendered visual directions (`mockups/`)
- [DECISIONS.md](DECISIONS.md) — Architecture, PipeWire safety, and security decisions
- [ISSUES.md](ISSUES.md) — Full 5-round QA issue & polish log (I-01 through I-16)
- [PROGRESS.md](PROGRESS.md) — Step-by-step execution log
- [NEEDS_HUMAN.md](NEEDS_HUMAN.md) — Items requiring an awake screen / human eyeball check
