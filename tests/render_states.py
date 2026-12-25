#!/usr/bin/env python3
"""Render all PatchBoard.qml states deterministically via QtQuick offscreen to screenshots/ for visual QA."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "screenshots"
OMARCHY = os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")


def build_large_snapshot() -> dict:
    sources = []
    dests = []
    cables = []
    names_s = [
        ("Spotify Desktop Client", "app-out", "running", 0.82, False),
        ("Firefox — Lo-Fi Synth Stream (Very Long Tab Title)", "app-out", "running", 0.65, False),
        ("Discord Voice Chat", "app-out", "running", 0.90, False),
        ("Shure MV7+ Studio Microphone", "mic", "running", 0.94, False),
        ("Internal Microphone Array", "mic", "idle", 0.50, True),
        ("Call Mix Virtual Bus", "bus", "running", 1.0, False),
        ("Stream Music Submix Bus", "bus", "idle", 0.75, False),
        ("MPV Player", "app-out", "idle", 0.60, False),
        ("Headphones (Monitor)", "monitor", "idle", 1.0, False),
    ]
    names_d = [
        ("Sennheiser HD 660S Headphones", "sink", "running", 0.85, False, True),
        ("Internal Speakers", "sink", "idle", 0.45, False, False),
        ("HDMI Studio Monitor Output", "sink", "idle", 0.40, True, False),
        ("OBS Studio Capture", "app-in", "running", 1.0, False, False),
        ("Discord Mic Input", "app-in", "running", 1.0, False, False),
        ("Call Mix Virtual Bus", "bus", "running", 1.0, False, False),
        ("Stream Music Submix Bus", "bus", "idle", 0.75, False, False),
        ("Audacity Recorder", "app-in", "idle", 1.0, False, False),
    ]
    for i, (lbl, role, st, vol, muted) in enumerate(names_s):
        sources.append({
            "key": f"src:{i}", "nodeId": 300 + i, "nodeName": f"node_s_{i}",
            "label": lbl, "subtitle": "", "role": role, "state": st, "channels": 2,
            "volume": vol, "muted": muted, "isDefault": i == 3, "isBus": role == "bus",
            "moduleId": 9000 + i if role == "bus" else -1, "ports": [f"s{i}:FL", f"s{i}:FR"],
        })
    for j, (lbl, role, st, vol, muted, is_def) in enumerate(names_d):
        dests.append({
            "key": f"dst:{j}", "nodeId": 400 + j, "nodeName": f"node_d_{j}",
            "label": lbl, "subtitle": "Bus In" if role == "bus" else "", "role": role,
            "state": st, "channels": 2, "volume": vol, "muted": muted, "isDefault": is_def,
            "isBus": role == "bus", "moduleId": 9000 + j if role == "bus" else -1,
            "ports": [f"d{j}:FL", f"d{j}:FR"],
        })
    for idx, (si, di) in enumerate([(0, 0), (0, 3), (1, 0), (2, 0), (3, 4), (3, 5), (5, 3)]):
        cables.append({
            "id": f"src:{si}->dst:{di}", "sourceKey": f"src:{si}", "destKey": f"dst:{di}",
            "sourceNodeName": f"node_s_{si}", "destNodeName": f"node_d_{di}",
            "sourceLabel": names_s[si][0], "destLabel": names_d[di][0],
            "sourceRole": names_s[si][1], "destRole": names_d[di][1],
            "active": True, "channelCount": 2, "linkIds": [idx * 2 + 1, idx * 2 + 2],
        })
    return {
        "ok": True, "pipewireReady": True, "previewMode": True,
        "sources": sources, "destinations": dests, "cables": cables,
        "buses": [], "scenes": [{"name": "Podcast Live", "buses": [], "cables": cables}],
    }


def build_malicious_snapshot() -> dict:
    return {
        "ok": True, "pipewireReady": True, "previewMode": True,
        "sources": [
            {
                "key": "src:m1", "nodeId": 501, "nodeName": "evil_app",
                "label": '<img src="https://evil.invalid/x"> <b>Injected App</b> ' + ("LongName" * 8),
                "subtitle": "<script>alert(1)</script>",
                "role": "app-out", "state": "running", "channels": 6,
                "volume": 1.35, "muted": False, "isDefault": False, "isBus": False, "moduleId": -1,
                "ports": ["e:1", "e:2"],
            },
            {
                "key": "src:m2", "nodeId": 502, "nodeName": "silent_mic",
                "label": "Muted Mic Array", "subtitle": "",
                "role": "mic", "state": "idle", "channels": 1,
                "volume": 0.0, "muted": True, "isDefault": True, "isBus": False, "moduleId": -1,
                "ports": ["m:1"],
            },
        ],
        "destinations": [
            {
                "key": "dst:m1", "nodeId": 601, "nodeName": "boosted_hp",
                "label": "Studio Headphones (Boosted)", "subtitle": "",
                "role": "sink", "state": "running", "channels": 2,
                "volume": 1.45, "muted": False, "isDefault": True, "isBus": False, "moduleId": -1,
                "ports": ["h:1", "h:2"],
            },
        ],
        "cables": [
            {
                "id": "src:m1->dst:m1", "sourceKey": "src:m1", "destKey": "dst:m1",
                "sourceNodeName": "evil_app", "destNodeName": "boosted_hp",
                "sourceLabel": "Injected App", "destLabel": "Studio Headphones",
                "sourceRole": "app-out", "destRole": "sink", "active": True, "channelCount": 2, "linkIds": [1, 2],
            },
        ],
        "buses": [], "scenes": [],
    }


def render_state(name: str, snapshot: dict, extra_props: str = "", light_theme: bool = False, delay_ms: int = 380, rtl: bool = False) -> list[str]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_png = OUT_DIR / f"{name}.png"
    if out_png.exists():
        out_png.unlink()

    work = tempfile.mkdtemp(prefix="patchbay-qa-")
    errors: list[str] = []
    try:
        cfg = Path(work) / "config"
        cfg.mkdir()
        for item in os.listdir(os.path.join(OMARCHY, "shell")):
            if item != "shell.qml":
                os.symlink(os.path.join(OMARCHY, "shell", item), cfg / item)

        board_url = json.dumps(f"file://{ROOT / 'PatchBoard.qml'}")
        i18n_url = json.dumps(f"file://{ROOT / 'i18n'}")
        snap_json = json.dumps(snapshot)
        out_json = json.dumps(str(out_png))

        light_override = ""
        if light_theme:
            light_override = """
    Timer {
      interval: 120
      running: true
      onTriggered: {
        Commons.Color.background = "#f4f3ef"
        Commons.Color.foreground = "#1c2224"
        Commons.Color.accent = "#0f766e"
        Commons.Color.warning = "#b45309"
        Commons.Color.urgent = "#be123c"
        Commons.Color.muted = "#5c666a"
        Commons.Color.popups.background = "#f8f7f3"
        Commons.Color.popups.text = "#1c2224"
        Commons.Color.popups.border = "#0f766e"
      }
    }
"""

        qml = f"""
import QtQuick
import QtQuick.Window
import Quickshell
import qs.Commons
import qs.Commons as Commons

ShellRoot {{
  id: root
  {light_override}

  Commons.Translations {{
    id: tr
    directory: {i18n_url}
  }}

  Window {{
    visible: true
    width: 780
    height: 620
    color: "transparent"

    Rectangle {{
      id: card
      anchors.centerIn: parent
      width: boardLoader.item ? boardLoader.item.implicitWidth + 28 : 692
      height: boardLoader.item ? boardLoader.item.implicitHeight + 28 : 420
      color: Commons.Color.popups.background
      border.width: 2
      border.color: Commons.Color.popups.border
      radius: Style.cornerRadius

      Loader {{
        id: boardLoader
        anchors.fill: parent
        anchors.margins: 14
        LayoutMirroring.enabled: {"true" if rtl else "false"}
        LayoutMirroring.childrenInherit: {"true" if rtl else "false"}
        source: {board_url}
        onLoaded: {{
          var d = {snap_json}
          item.strings = tr
          item.sources = d.sources || []
          item.destinations = d.destinations || []
          item.cables = d.cables || []
          item.scenes = d.scenes || []
          item.pipewireReady = d.pipewireReady !== false
          item.previewMode = !!d.previewMode
          item.errorMessage = d.error || ""
          item.panelOpen = true
          {extra_props}
        }}
      }}
    }}
  }}

  Timer {{
    interval: {delay_ms}
    running: true
    onTriggered: {{
      card.grabToImage(function(res) {{
        res.saveToFile({out_json})
        Qt.quit()
      }})
    }}
  }}
}}
"""
        (cfg / "shell.qml").write_text(qml, encoding="utf-8")
        env = os.environ.copy()
        env["QT_QPA_PLATFORM"] = "offscreen"
        env["QT_SCALE_FACTOR"] = "2"
        res = subprocess.run(["timeout", "10", "quickshell", "-p", str(cfg)], capture_output=True, text=True, env=env)
        for line in (res.stderr + "\n" + res.stdout).splitlines():
            if any(k in line for k in ("ERROR", "WARN", "TypeError", "ReferenceError", "Unable to assign")):
                if not any(ok in line for ok in ("No theme", "Qt.Quick.Window", "qt.qpa.", "offscreen", "Failed to create wl_display", "Hyprland", "hyprland-toplevel", "--- WARNING ---", "wayland")):
                    errors.append(line.strip())
        if not out_png.exists():
            errors.append(f"Missing output PNG: {out_png}")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return errors


def main() -> int:
    live_raw = subprocess.check_output(["python3", str(ROOT / "patchbay-ctl.py"), "snapshot"], text=True)
    demo_raw = subprocess.check_output(["python3", str(ROOT / "patchbay-ctl.py"), "demo-snapshot"], text=True)
    live = json.loads(live_raw)
    demo = json.loads(demo_raw)
    large = build_large_snapshot()
    malicious = build_malicious_snapshot()
    err_snap = {"ok": False, "pipewireReady": False, "error": "pw-dump failed: PipeWire daemon not running", "sources": [], "destinations": [], "cables": [], "scenes": []}

    cases = [
        ("state-live", live, "", False, 380, False),
        ("state-studio", demo, 'item.statusMessage = "Patched Spotify → Headphone Jack"', False, 380, False),
        ("state-hover-cable", demo, "item.hoveredCableIndex = 1", False, 380, False),
        ("state-armed", demo, 'item.armedSide = "source"; item.armedKey = "src:101"; item.selectedDestIndex = 1', False, 380, False),
        ("state-armed-unplug", demo, 'item.armedSide = "source"; item.armedKey = "src:101"; item.selectedDestIndex = 0', False, 380, False),
        ("state-scenes", demo, "item.scenesOpen = true", False, 380, False),
        ("state-error", err_snap, "", False, 380, False),
        ("state-large", large, "", False, 380, False),
        ("state-light-theme", demo, "", True, 450, False),
        ("state-rtl", demo, "", False, 380, True),
        ("state-malicious-input", malicious, "", False, 380, False),
        ("anim-frame-1", demo, "", False, 320, False),
        ("anim-frame-2", demo, "", False, 920, False),
    ]

    failed = False
    for name, snap, extra, is_light, delay, is_rtl in cases:
        errs = render_state(name, snap, extra, light_theme=is_light, delay_ms=delay, rtl=is_rtl)
        status = "OK" if not errs else f"ISSUES ({len(errs)})"
        print(f"  {name:20s} -> {status}")
        for e in errs:
            print(f"    ! {e}")
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
