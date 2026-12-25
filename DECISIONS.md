# Architecture & Product Decisions

## D01 — Plugin Identity & Packaging
- **ID:** `thecountwaits.patchbay`
- **Name:** `Patchbay`
- **Kind:** `bar-widget` (extends Omarchy `Panel` + `KeyboardPanel` + `WidgetButton` + `ShellIpc`).
- **Repo layout:** `manifest.json` at repository root so `omarchy plugin add <git-url> --enable` works directly without wrappers.

## D02 — Stereo-Bundled Patch Cables (Not Raw Mono Spaghetti)
- Tools like `qpwgraph` overwhelm users with separate `FL` and `FR` (or 5.1) wires for every stereo app.
- **Decision:** Group each PipeWire node's ports into logical stereo/mono **Output Jacks** and **Input Jacks**. Plugging a single cable links `FL→FL` and `FR→FR` (or fans mono `MONO→FL+FR` automatically) via `pw-link`. A crisp `2ch` / `1ch` badge communicates channel topology cleanly.

## D03 — Safe PipeWire Inspection Without Unbound `PwNode.properties`
- Built-in `omarchy.audio/Panel.qml` explicitly warns that reading `PwNode.properties` on unbound Quickshell PipeWire nodes can destabilize `omarchy-shell` when capture streams appear.
- **Decision:** Keep all PipeWire graph inspection and mutation in a fast, zero-dependency helper script (`patchbay-ctl.py`) using `pw-dump`, `pw-link`, `pactl`, and `wpctl` invoked via `Quickshell.Io.Process` **only while the panel is open or on explicit user action**. When closed/idle, the bar widget runs zero timers and zero background processes.

## D04 — Zero External Dependencies & Local-Only State
- Uses only tools preinstalled on every Omarchy system: `python3`, `pw-dump`, `pw-link`, `wpctl`, `pactl`.
- Saved Patch Scenes live locally in `~/.local/state/omarchy/patchbay/scenes.json` (atomic writes, strict JSON size/schema bounds).
- Virtual Buses created by Patchbay are explicitly prefixed (`patchbay_bus_`) so Patchbay can identify, badge, and cleanly tear down only its own virtual buses without touching system audio config.

## D05 — Security & UI Safety
- Every QML `Text` element uses a local `PlainText` component (`textFormat: Text.PlainText`).
- Any dynamic PipeWire node name/description passed to `WidgetButton.tooltipText` or notifications is sanitized (stripping `<`, `>`, control chars, and bounding length) and covered by automated regression tests.
- All external commands are invoked with argument arrays (`Process { command: [...] }`) — never shell string interpolation (`sh -c` with untrusted node names).

## D06 — Full Theme, i18n, Motion & Accessibility Support
- All colors come exclusively from `Commons.Color.*` (`popups`, `bar`, `accent`, `foreground`, `urgent`, etc.) — zero hardcoded theme palettes, zero unqualified `Color.*` (100% Qt 6.12 / Omarchy 4.5+ compatible).
- All user-visible strings live in `i18n/en.json` read via `Commons.Translations`.
- All animations use `Style.duration(ms)` and `Style.easeOut` / `Easing.OutCubic` (<300ms, scale ≥ 0.96, zero bounce).
- Full keyboard workflow (`↑/↓`, `←/→`, `Tab`, `Space`/`Enter`, `M`, `V`, `S`, `R`, `X`, `Esc`) in addition to drag-and-drop and click-to-patch mouse interaction.
