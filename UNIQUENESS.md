# Uniqueness Research & Idea Selection

## Goal
Invent one original native Omarchy Linux shell plugin (`~/.config/omarchy/plugins/thecountwaits.<slug>/`) that uses capabilities unique to Omarchy + Hyprland + Quickshell + Linux, avoids saturated categories (launchers, clipboards, system monitors, timers, chat clients, basic volume sliders, wallpaper pickers), and delivers a genuine *"wait, how does this not exist already?"* moment worth opening every week.

---

## 35 Raw Ideas Explored

### First 10 (Obvious / Rejected Baseline)
1. Localhost Port Bar Widget — lists listening TCP ports. *(Already exists: `Portwatch` / `omarchy-ports`.)*
2. Hyprland Keycast HUD — on-screen keystroke display. *(Already exists: `omakeez`, `showmethekey`.)*
3. Agent Soundboard — chimes on CLI agent completion. *(Gimmicky.)*
4. Workspace Snapshot Saver — save/restore Hyprland windows. *(Window manager adjacent; overlaps `Spaces` / `Station`.)*
5. Per-App Notification Silencer — simple mute rules. *(Settings tweak.)*
6. Battery Charge Limiter Toggle — 80% threshold switch. *(Hardware-specific, narrow.)*
7. Git Dirty Repo Pill — counts dirty git repos. *(Familiar dev widget.)*
8. SSH Tunnel Manager — toggles SSH port forwards. *(Niche utility.)*
9. Quick Scratchpad Drawer — toggleable scratchpad indicator. *(Window manager adjacent.)*
10. Localhost LAN QR Code — QR for localhost. *(One-trick utility.)*

### Next 25 (Deeper Cuts from Linux, PipeWire, Hyprland & Physical Instruments)
11. **PipeWire Visual Cable Patchbay (`Patchbay`)** — Theme-native modular audio patchbay unfolding from the Omarchy bar: catenary-draped glowing stereo patch cables on QtQuick `Canvas`, drag/click/keyboard patching between live PipeWire apps, mics, speakers, and 1-click Virtual Audio Buses (`module-null-sink`), plus routing recipes and saved Patch Scenes.
12. **Live Hyprland Desktop Blueprint / X-Ray (`Blueprint`)** — Fullscreen click-through layer-shell schematic aligned to visible Hyprland windows showing PID tree, open ports, git branch, audio, and geometry.
13. **Spatial Hyprland Foley Synthesizer (`Foley`)** — Subtle panned foley cues on window tile/workspace moves. *(Audio-only; low visual shareability.)*
14. **Darkroom Reading Aperture (`Aperture`)** — Layer-shell matte dimming outside active window. *(Overlaps Hyprland built-in `dim_inactive`.)*
15. **Localhost Switchboard (`Switchboard`)** — Live HTTP health/latency switchboard mapped to spawning terminals. *(Overlaps `Portwatch`.)*
16. **Optical Pixel Loupe & Theme-Token Eyedropper (`Loupe`)** — Magnifier + WCAG contrast + Omarchy token matcher. *(Overlaps `omarchy-chroma` and `omarchy-color-picker`.)*
17. **Desk Seismograph (`Seismo`)** — Ink-needle chart of disk/net/window pulses. *(System monitor adjacent — excluded.)*
18. **Rolling 60s PipeWire Audio Tape Loop (`Tape`)** — RAM ring buffer to snip the last 30s of audio. *(Overlaps `Reel` and `OmaBroadcast` replay buffers.)*
19. **Git Worktree Constellation (`Constellation`)** — Spatial map of git repos across open terminals via `/proc/<pid>/cwd`. *(Useful, overlaps repo/port tools.)*
20. **Magnetic Screen-Edge Drop Shelf (`Ledge`)** — Wayland Yoink-style file stash. *(Wayland DnD into layer-shell surfaces is fragile across Chromium/XWayland.)*
21. **Desktop Session Filmstrip (`Reel`)** — Thumbnail breadcrumb timeline. *(Privacy concerns; Recall-like.)*
22. **Window-to-Window Synapse Tethers (`Tether`)** — Visual links between coupled windows (server terminal <-> browser). *(Fragile heuristics when browser URLs aren't exposed.)*
23. **Demo Director Stage (`Director`)** — 16:9/9:16 cinema framing + auto-redacting private windows for recordings. *(Niche to recording sessions.)*
24. **AI Agent Air-Traffic Control (`Tower`)** — Live runway strip of running vs waiting-for-input CLI agents across workspaces. *(Overlaps `omarchy.agents`, `harlanljones/omarchy-agents`, `DEN`, `Infomarchy`.)*
25. **Accessibility & Paper Shader Lens (`Prism`)** — Colorblindness / grayscale / e-ink shaders. *(Overlaps Cyberdeck / Night Light.)*
26. **Hardware USB-C / PCIe Port Map (`BusMap`)** — Physical port power/link topology. *(Motherboard/chassis geometry varies wildly.)*
27. **Activity-Reactive Ambient Soundscape (`Drift`)** — Generative PipeWire rain/noise ducking on calls. *(Low visual punch.)*
28. **Hyprland Gesture Calligraphy Trail (`Trace`)** — Fading trails for demos. *(Visual toy, not weekly utility.)*
29. **Hot-Reload Build Radar (`Pulse`)** — File-change diff seismograph across projects. *(Noisy, niche.)*
30. **Per-Window Privacy Veil (`Veil`)** — Window-tracked frosted redaction cards. *(Overlaps Hyprland `noscreenshare` + `hypr-invisishare`; layer-shell occludes floating windows on top.)*
31. **Zero-Config Long-Running Terminal Beacon (`Beacon`)** — Tracks `>5s` terminal commands via `/proc`. *(Nice utility, less visual "wow" factor than Patchbay.)*
32. **MIDI-to-Hyprland Tactile Surface (`Deck`)** — Bind MIDI knobs to Hyprland/PipeWire. *(Requires external MIDI hardware.)*
33. **Thermal & Fan Acoustic Curve Sculptor (`Breeze`)** — Visual fan curve editor. *(Requires root/hwmon vendor quirks.)*
34. **Live PipeWire Latency & Quantum Oscilloscope (`Scope`)** — Audio DSP telemetry. *(Overlaps `omarchy-pro-audio`.)*
35. **Multi-Monitor Cursor Warp Portal (`Portal`)** — Visual edge portals between mismatched DPI displays. *(Only useful on asymmetric multi-monitor desks.)*

---

## Shortlist of 6 & Exhaustive Uniqueness Audit

### 1. `Patchbay` (Selected Winner)
**Searches performed (10+ queries across `plugins.omarchy.org`, GitHub, Reddit, HN, web):**
- `plugins.omarchy.org/?q=patchbay` → 0 results
- `plugins.omarchy.org/?q=pipewire` → 0 results
- `plugins.omarchy.org/?q=pw-link` → 0 results
- `plugins.omarchy.org/?q=audio-router` → 0 results
- `plugins.omarchy.org/?q=loopback` → 0 results
- `plugins.omarchy.org/?q=virtual-sink` → 0 results
- `plugins.omarchy.org/?q=mixer` → 0 results
- GitHub search: `omarchy pipewire OR patchbay OR audio routing` → 0 repos
- GitHub search: `quickshell pipewire patchbay OR audio router` → 0 repos
- Web search: `"pipewire" "patchbay" ("quickshell" OR "omarchy" OR "waybar" OR "ags" OR "eww" OR "hyprland")`
- Web search: `"pw-link" ("quickshell" OR "omarchy" OR "qml" OR "bar widget" OR "popup")`
- Web search: `"audio routing" OR "virtual sink" OR "route app to mic" ("omarchy" OR "quickshell" OR "plugins.omarchy.org")`
- Web search: `"omarchy" "audio" plugin github.com site:github.com`
- Web search: `"qpwgraph" OR "helvum" OR "coppwr" OR "sonusmix" OR "cable" pipewire alternative bar widget OR quickshell OR omarchy`

**Closest existing products & how Patchbay differs fundamentally:**
- **`omarchy.audio` (built-in)** — Standard volume sliders and single default input/output selector. Cannot patch app-to-app, split an app across multiple outputs, visualize links, or create virtual buses.
- **`luoshuu/omarchy-audio-control`, `thevideinfra/omaudiopanel`, `AROICE-HQ/omarchy-audio`, `raeganwyble/per-app-audio`** — Traditional dropdown/list audio panels replacing Omarchy's default volume panel. None provide a visual node-and-cable patchbay, interactive catenary cable dragging/plugging, arbitrary PipeWire port linking (`pw-link`), or 1-click Virtual Audio Bus creation.
- **`fortymileswest/omarchy-pro-audio` & `bjarneo/preamp`** — Sample-rate/xrun diagnostics and 10-band AutoEq equalizer respectively; neither is a patchbay or cable router.
- **`qpwgraph` / `Helvum` / `Carla` / `Coppwr` / `Apricott`** — Standalone desktop window apps (Qt/GTK/TUI) outside the shell, un-themed, cluttering raw mono FL/FR ports across an unbounded 2D canvas, without Omarchy bar integration, keyboard-first bar panel ergonomics, or 1-click Virtual Bus recipes.

**Verdict:** **No equivalent found** across `plugins.omarchy.org` (6,138 plugins), GitHub, Reddit, or web searches.

### 2. `Blueprint` (Dropped)
- **Closest existing:** `omawhy` (Hyprland rule inspector), `Portwatch` / `omarchy-ports` (local TCP ports mapped to Git repos), `omarchy-process-monitor` (recursive PID memory trees). Together these cover most of Blueprint's daily utility, and a full-screen overlay competes with `omawhy`.

### 3. `Tower` (Dropped)
- **Closest existing:** `omarchy.agents` (built-in), `harlanljones/omarchy-agents`, `Infomarchy`, `DEN`. The AI-agent monitoring bar category is already crowded on Omarchy.

### 4. `Veil` (Dropped)
- **Closest existing:** Hyprland native `windowrulev2 = noscreenshare` and `hypr-invisishare`. Also faces a real Wayland layer-shell stacking constraint with overlapping floating windows.

### 5. `Tape` (Dropped)
- **Closest existing:** `tahadx/reel` and `OmaBroadcast` already provide rolling replay buffers in the Omarchy bar, and passive always-on audio capture conflicts with Omarchy's zero-idle-process guideline.

### 6. `Loupe` (Dropped)
- **Closest existing:** `ajanraj/omarchy-chroma` (eyedropper + WCAG 2.2 contrast checker + palette history) and `manateelazycat/omarchy-color-picker` (8× circular pixel magnifier).

---

## Live Prototype Verification (Riskiest Technical Part)
Tested on this live Omarchy Linux machine (PipeWire `1.6.12`, WirePlumber):
1. `pw-dump` returned full JSON graph of all live nodes, ports, directions, states, and links in <30ms.
2. `pactl load-module module-null-sink sink_name=patchbay_proto_bus ...` cleanly spawned a stereo Virtual Audio Bus with both `playback_FL/FR` and `monitor_FL/FR` ports.
3. `pw-link <source_port> <dest_port>` patched live ports immediately and appeared in `pw-link -l`.
4. `pw-link -d` unpatched cleanly and `pactl unload-module` tore down the virtual bus with zero leftover artifacts.

## Why Patchbay Wins
1. **Uniquely Linux/Omarchy:** Impossible natively on macOS without paid kernel-level routing software (Loopback costs \$99). PipeWire makes every app, mic, speaker, and virtual bus a first-class patchable studio jack.
2. **Instant 3-second visual comprehension:** Unfolding a theme-matched modular audio patchbay with real draped Bezier cables right out of the Omarchy bar is immediately legible and irresistibly shareable.
3. **Real weekly utility:** Routing a browser or music player into a call mic, splitting game/music audio to headphones while sending voice to speakers, duplicating audio to OBS + headphones, or saving/recalling studio routing scenes in one keypress.
