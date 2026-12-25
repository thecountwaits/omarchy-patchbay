# Patchbay — Design Brief

## The Feeling
**Precision studio hardware built directly into your Linux status bar.**
Inspired by Braun RT20 audio instruments, Teenage Engineering Field faceplates, and SSL 4000 studio patchbays — stripped of skeuomorphic clutter and rendered natively in your live Omarchy theme. It should feel calm, machined, tactile, and unmistakably *not* another generic rounded-card web widget.

## The Signature Moment
Clicking the minimalist 3.5mm minijack icon (`󱡬`) in the Omarchy bar (or pressing your bound hotkey) smoothly unfolds a three-column modular patchbay directly out of the bar:
- **Left bay:** Live PipeWire audio **Sources** (playing apps, microphones, and virtual bus monitors) with machined 3.5mm output jack sockets.
- **Center Patch Well:** A recessed dark instrument channel where **physical catenary-draped patch cables** arc cleanly between connected jacks, casting subtle depth shadows over the well's precision grid — with gentle animated signal pulses gliding along active `running` streams.
- **Right bay:** Live PipeWire **Destinations** (speakers, headphones, HDMI, capture apps like OBS/Discord, and virtual buses) with matching input jack sockets.

Grabbing any output jack pulls a live tensioned cable that tracks your cursor and *snaps* into any input jack to create a real stereo-bundled PipeWire link (`pw-link`). Or do the entire thing hands-on-keyboard (`↑/↓` select, `Space`/`Enter` arm or patch, `←/→`/`Tab` jump bays, `M` mute, `V` spawn virtual bus, `S` scenes, `X` unplug).

## Main Interactions
1. **Drag-to-Patch:** Press & drag from any Source jack socket to any Destination jack socket (or vice versa) to plug a real stereo PipeWire cable; drag onto an already-connected socket to toggle/unplug.
2. **Click-to-Patch & Keyboard-to-Patch:** Click a Source jack (or press `Space`/`Enter`) to **arm** it — a live preview cord follows your cursor or destination keyboard cursor, and compatible sockets highlight gently. Click/press `Space`/`Enter` on a Destination to plug or unplug.
3. **Unplug Anytime:** Click an existing cable's midpoint badge, press `X`/`Delete` on a focused cable/jack, or click "Unplug" on a connected pair.
4. **Per-Node Level & Mute:** Click the node's icon (or press `M`) to toggle mute; click/drag the integrated 4px level rail or scroll wheel over any node to adjust volume (`wpctl set-volume`) smoothly.
5. **1-Click Virtual Audio Bus (`+ Bus` / `V`):** Spawns a real PipeWire stereo null-sink (`pactl load-module module-null-sink`), appearing immediately on both bays (Destination `Bus In` + Source `Bus Monitor`) so you can merge apps or route a browser straight into a call's microphone — with a one-click trash button on Patchbay-owned buses for clean teardown.
6. **Patch Scenes (`Scenes` / `S`):** Save your current virtual buses + cables as named local snapshots (`~/.local/state/omarchy/patchbay/scenes.json`) and recall them in one click.

## Visual Direction Comparison (Rendered Mockups)
All three directions were rendered live in Quickshell using Omarchy's active theme tokens (`mockups/`):

| Direction | Mockup | Strengths | Weaknesses | Verdict |
|---|---|---|---|---|
| **A — Studio Rack Patchbay** | `mockups/direction-a-studio-rack.png` | Immediate 3-second clarity; real draped catenary cables show 1-to-many splits & many-to-1 bus merges effortlessly; unmistakable hardware instrument identity. | Requires careful fixed/fitted panel sizing and scrollable bays when >6 nodes exist. | **SELECTED** |
| **B — EMS Crosspoint Pin Matrix** | `mockups/direction-b-pin-matrix.png` | High density for many nodes. | Abbreviated headers (`HDP`, `SPK`, `OBS`) fail the 10-second comprehension test; loses the tactile joy of dragging physical cables. | Rejected |
| **C — Signal-Flow Tape Strips** | `mockups/direction-c-tape-strips.png` | Simple for 1-to-1 routes. | Collapses fan-out splits and virtual bus merges into text lists; looks like an ordinary audio mixer. | Rejected |

### Refinement Notes Taken Forward from Direction A's Mockup
1. **Flush Recessed Patch Well:** Span the recessed center well flush between the Left and Right bays (eliminating empty outer margins inside the rack) and add a subtle precision dot matrix inside the well.
2. **Dynamic Fitted Height:** Compute exact card height from the live node count (capped to `availableCardHeight` with smooth `Flickable` scrolling for large graphs, so 3 nodes look tight and 16 nodes never overflow).
3. **Harmonious Cable Palette:** Derive 5 distinct high-contrast cable colors dynamically from `Commons.Color.accent`, `Commons.Color.warning`, `Commons.Color.foreground`, `Commons.Color.urgent`, and a rotated accent hue so crossing cables remain legible in **both light and dark** Omarchy themes.

## Typography, Color & Motion
- **Typography:** Strictly `Style.font.family` across all labels (`Style.font.subtitle` header, `Style.font.body` node names, `Style.font.caption` monospace channel/state tags like `2ch · LIVE` and `BUS`). Every text node uses `PlainText` (`textFormat: Text.PlainText`).
- **Color:** 100% live Omarchy theme via `Commons.Color.*` (`popups.background`, `popups.text`, `popups.border`, `accent`, `warning`, `urgent`, `muted`, `bar.text`). Zero hardcoded theme palettes; automatically adapts to light and dark themes.
- **Motion:**
  - Open/close morph & fade inherited from Omarchy's `KeyboardPanel`.
  - Hover/selection transitions use `Style.duration(150)` + `Easing.OutCubic`.
  - Active cable signal pulse glides gently at 2.4s/cycle ONLY while the panel is open, a stream is `running`, and animations are enabled (`Style.duration(1) > 0`).
  - Zero timers or processes when closed.
- **Sound:** Silent by default (audio engineers hate UI clicks bleeding into studio monitoring); PipeWire audio routing changes are heard immediately in the user's actual audio stream.
- **Accessibility:** Full keyboard control via `PanelKeyCatcher` (`↑/↓/←/→`, `hjkl`, `Tab`, `Space`, `Enter`, `M`, `V`, `S`, `X`, `R`, `Esc`), RTL mirroring support, high contrast borders, Reduce Motion support (`Style.duration()`), and translated strings (`i18n/en.json`).
