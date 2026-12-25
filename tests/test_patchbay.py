#!/usr/bin/env python3
"""Automated unit, security, static QML, and live PipeWire integration tests for Omarchy Patchbay."""

import importlib.util
import json
import os
import re
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CTL_PATH = ROOT / "patchbay-ctl.py"

spec = importlib.util.spec_from_file_location("patchbay_ctl", CTL_PATH)
ctl = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(ctl)


class TestSanitizationAndPairing(unittest.TestCase):
    def test_markup_neutralization(self):
        evil = '<img src="https://example.invalid/tracker"> <b>Spotify</b>\n\x07Live'
        cleaned = ctl.sanitize_text(evil)
        self.assertNotIn("<", cleaned)
        self.assertNotIn(">", cleaned)
        self.assertNotIn("\x07", cleaned)
        self.assertIn("Spotify", cleaned)

    def test_length_bounding(self):
        long_str = "A" * 500
        cleaned = ctl.sanitize_text(long_str, 40)
        self.assertLessEqual(len(cleaned), 40)
        self.assertTrue(cleaned.endswith("…"))

    def test_port_pairing_modes(self):
        # Stereo 1:1
        self.assertEqual(
            ctl.pair_ports(["a:FL", "a:FR"], ["b:FL", "b:FR"]),
            [("a:FL", "b:FL"), ("a:FR", "b:FR")],
        )
        # Mono -> Stereo fan-out
        self.assertEqual(
            ctl.pair_ports(["mic:MONO"], ["bus:FL", "bus:FR"]),
            [("mic:MONO", "bus:FL"), ("mic:MONO", "bus:FR")],
        )
        # Stereo -> Mono fold
        self.assertEqual(
            ctl.pair_ports(["app:FL", "app:FR"], ["rec:MONO"]),
            [("app:FL", "rec:MONO"), ("app:FR", "rec:MONO")],
        )
        # Empty ports
        self.assertEqual(ctl.pair_ports([], ["b:FL"]), [])


class TestGraphParsing(unittest.TestCase):
    def test_empty_dump(self):
        g = ctl.build_graph_from_dump([])
        self.assertTrue(g["ok"])
        self.assertEqual(g["sources"], [])
        self.assertEqual(g["destinations"], [])
        self.assertEqual(g["cables"], [])

    def test_stereo_aggregation_and_bus_exposure(self):
        dump = [
            {
                "id": 10, "type": "PipeWire:Interface:Node",
                "info": {"state": "running", "props": {"media.class": "Stream/Output/Audio", "node.name": "spotify", "application.name": "<b>Spotify</b>"}},
            },
            {
                "id": 20, "type": "PipeWire:Interface:Node",
                "info": {"state": "running", "props": {"media.class": "Audio/Sink", "node.name": "patchbay_bus_mix", "node.description": "Studio Mix"}},
            },
            {"id": 101, "type": "PipeWire:Interface:Port", "info": {"direction": "output", "props": {"node.id": 10, "port.name": "output_FL", "audio.channel": "FL"}}},
            {"id": 102, "type": "PipeWire:Interface:Port", "info": {"direction": "output", "props": {"node.id": 10, "port.name": "output_FR", "audio.channel": "FR"}}},
            {"id": 201, "type": "PipeWire:Interface:Port", "info": {"direction": "input", "props": {"node.id": 20, "port.name": "playback_FL", "audio.channel": "FL"}}},
            {"id": 202, "type": "PipeWire:Interface:Port", "info": {"direction": "input", "props": {"node.id": 20, "port.name": "playback_FR", "audio.channel": "FR"}}},
            {"id": 203, "type": "PipeWire:Interface:Port", "info": {"direction": "output", "props": {"node.id": 20, "port.name": "monitor_FL", "audio.channel": "FL"}}},
            {"id": 204, "type": "PipeWire:Interface:Port", "info": {"direction": "output", "props": {"node.id": 20, "port.name": "monitor_FR", "audio.channel": "FR"}}},
            {"id": 301, "type": "PipeWire:Interface:Link", "info": {"state": "active", "output-port-id": 101, "input-port-id": 201}},
            {"id": 302, "type": "PipeWire:Interface:Link", "info": {"state": "active", "output-port-id": 102, "input-port-id": 202}},
        ]
        g = ctl.build_graph_from_dump(dump, bus_modules={"patchbay_bus_mix": 777})
        self.assertEqual(len(g["sources"]), 2)  # Spotify + Studio Mix monitor
        self.assertEqual(len(g["destinations"]), 1)  # Studio Mix in
        self.assertEqual(len(g["cables"]), 1)  # 2 mono links collapsed into 1 stereo cable!
        self.assertEqual(g["cables"][0]["channelCount"], 2)
        self.assertTrue(g["cables"][0]["active"])
        self.assertEqual(g["sources"][0]["label"], "bSpotify/b")
        self.assertNotIn("<", g["sources"][0]["label"])
        self.assertEqual(g["buses"][0]["moduleId"], 777)

    def test_huge_graph_bounded(self):
        dump = []
        for i in range(1, 70):
            dump.append({
                "id": i, "type": "PipeWire:Interface:Node",
                "info": {"state": "idle", "props": {"media.class": "Audio/Sink", "node.name": f"sink_{i}", "node.description": f"Sink {i}"}},
            })
            dump.append({
                "id": 1000 + i, "type": "PipeWire:Interface:Port",
                "info": {"direction": "input", "props": {"node.id": i, "port.name": "playback_FL", "audio.channel": "FL"}},
            })
        g = ctl.build_graph_from_dump(dump)
        self.assertLessEqual(len(g["destinations"]), ctl.MAX_NODES)


class TestStaticQmlAndManifest(unittest.TestCase):
    def test_omarchy_plugin_validate(self):
        res = subprocess.run(["omarchy", "plugin", "validate", str(ROOT)], capture_output=True, text=True)
        self.assertEqual(res.returncode, 0, msg=f"validate failed: {res.stderr}")

    def test_qml_safety_and_qt612_compatibility(self):
        qml_files = list(ROOT.glob("*.qml"))
        self.assertGreaterEqual(len(qml_files), 4)
        for qf in qml_files:
            content = qf.read_text(encoding="utf-8")
            # No unqualified Color.* (must be Commons.Color.*)
            unqualified = re.findall(r"(?<![A-Za-z0-9_.])Color\.", content)
            self.assertEqual(unqualified, [], msg=f"Unqualified Color.* in {qf.name}")
            # No bare Text { outside PlainText.qml
            if qf.name != "PlainText.qml":
                bare_text = re.findall(r"(?<![A-Za-z0-9_])Text\s*\{", content)
                self.assertEqual(bare_text, [], msg=f"Bare Text in {qf.name}; use PlainText")
            # No shell command string interpolation
            self.assertNotIn("sh -c", content, msg=f"Avoid sh -c in {qf.name}")
            self.assertNotIn("bash -c", content, msg=f"Avoid bash -c in {qf.name}")

    def test_i18n_valid_json(self):
        en = json.loads((ROOT / "i18n" / "en.json").read_text(encoding="utf-8"))
        self.assertIn("title", en)
        self.assertIn("badge.patches", en)
        self.assertIn("one", en["badge.patches"])
        self.assertIn("other", en["badge.patches"])


class TestSecurityGuards(unittest.TestCase):
    def test_refuse_non_patchbay_module_unload(self):
        res = ctl.cmd_remove_bus("1")
        self.assertFalse(res["ok"])
        self.assertIn("Refusing", res["error"])
        res2 = ctl.cmd_remove_bus("alsa_output.platform-speaker")
        self.assertFalse(res2["ok"])


class TestPatchModelJsViaQuickshell(unittest.TestCase):
    def test_js_helpers_and_feedback_loop_guard(self):
        with tempfile.TemporaryDirectory(prefix="patchbay-jstest-") as tmpdir:
            cfg = Path(tmpdir) / "config"
            cfg.mkdir()
            omarchy = os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")
            for item in os.listdir(os.path.join(omarchy, "shell")):
                if item != "shell.qml":
                    os.symlink(os.path.join(omarchy, "shell", item), cfg / item)
            model_url = json.dumps(f"file://{ROOT / 'PatchModel.js'}")
            qml = f"""
import QtQuick
import Quickshell
import {model_url} as M

ShellRoot {{
  Component.onCompleted: {{
    var failures = []
    function assertEq(a, b, msg) {{ if (a !== b) failures.push(msg + ": got=" + a + " exp=" + b) }}
    function assertTrue(c, msg) {{ if (!c) failures.push(msg) }}

    // 1. Markup neutralization & bounding
    var clean = M.sanitizeText('<img src="https://evil.invalid"> <b>Hi</b>\\n\\tWorld', 20)
    assertTrue(clean.indexOf("<") < 0 && clean.indexOf(">") < 0, "markup stripped")
    assertTrue(clean.length <= 20, "bounded length")

    // 2. Scene name validation
    assertEq(M.validateSceneName("Call + Music!! <script>"), "Call + Music script", "scene name sanitized")

    // 3. Feedback loop guard (bus monitor cannot patch into its own bus input)
    var busOut = {{ nodeId: 104, nodeName: "patchbay_bus_mix", ports: ["p:mon_FL"] }}
    var busIn  = {{ nodeId: 104, nodeName: "patchbay_bus_mix", ports: ["p:play_FL"] }}
    var spkIn  = {{ nodeId: 201, nodeName: "alsa_spk", ports: ["s:play_FL"] }}
    assertEq(M.canPatch(busOut, busIn), false, "blocks self-feedback loop")
    assertEq(M.canPatch(busOut, spkIn), true, "allows valid cross-node patch")

    // 4. Bezier geometry and hit-testing
    var b = M.cableBezier(100, 50, 300, 150, 0)
    var mid = M.evalBezier(b, 0.5)
    assertTrue(mid.x > 150 && mid.x < 250, "midpoint x inside well")
    var idx = M.hitTestCables(mid.x, mid.y, [{{ bezier: b }}], 12)
    assertEq(idx, 0, "hit-test detects midpoint")
    var miss = M.hitTestCables(10, 10, [{{ bezier: b }}], 12)
    assertEq(miss, -1, "hit-test rejects far point")

    // 5. Volume clamping
    assertEq(M.clampVolume(-0.5), 0, "clamp min")
    assertEq(M.clampVolume(2.5), 1.5, "clamp max")
    assertEq(M.formatVolumePercent(1.35), "135%", "format boosted percent")

    if (failures.length > 0) {{
      console.log("JS_TEST_FAIL " + failures.join(" | "))
    }} else {{
      console.log("JS_TEST_PASS")
    }}
    Qt.quit()
  }}
}}
"""
            (cfg / "shell.qml").write_text(qml, encoding="utf-8")
            env = os.environ.copy()
            env["QT_QPA_PLATFORM"] = "offscreen"
            res = subprocess.run(["timeout", "8", "quickshell", "-p", str(cfg)], capture_output=True, text=True, env=env)
            combined = res.stdout + "\n" + res.stderr
            self.assertIn("JS_TEST_PASS", combined, msg=f"JS tests failed:\n{combined}")


class TestLivePipewireRoundTrip(unittest.TestCase):
    def test_live_bus_link_scene_lifecycle(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            old_xdg = os.environ.get("XDG_STATE_HOME")
            os.environ["XDG_STATE_HOME"] = tmpdir
            created_bus_name = None
            try:
                snap0 = ctl.cmd_snapshot()
                self.assertTrue(snap0["ok"], msg=snap0.get("error"))
                self.assertTrue(snap0["pipewireReady"])

                # 1. Create a real virtual bus
                b = ctl.cmd_create_bus("QA Test Bus")
                self.assertTrue(b["ok"], msg=b)
                created_bus_name = b["nodeName"]
                time.sleep(0.25)

                snap1 = ctl.cmd_snapshot()
                self.assertTrue(any(x["nodeName"] == created_bus_name for x in snap1["destinations"]))
                self.assertTrue(any(x["nodeName"] == created_bus_name for x in snap1["sources"]))

                # 2. Patch first non-bus source -> virtual bus
                src = next((s for s in snap1["sources"] if not s["isBus"]), None)
                dst = next((d for d in snap1["destinations"] if d["nodeName"] == created_bus_name), None)
                if src and dst:
                    lk = ctl.cmd_link(src["ports"], dst["ports"], unlink=False)
                    self.assertTrue(lk["ok"], msg=lk)
                    time.sleep(0.15)
                    snap2 = ctl.cmd_snapshot()
                    self.assertTrue(
                        any(c["sourceNodeName"] == src["nodeName"] and c["destNodeName"] == created_bus_name for c in snap2["cables"]),
                        msg=f"Expected cable not found in {snap2['cables']}",
                    )

                    # 3. Save scene, tear down bus, recall scene, verify restored!
                    sv = ctl.cmd_save_scene("QA Scene")
                    self.assertTrue(sv["ok"], msg=sv)
                    rm = ctl.cmd_remove_bus(created_bus_name)
                    self.assertTrue(rm["ok"], msg=rm)
                    time.sleep(0.2)

                    ap = ctl.cmd_apply_scene("QA Scene")
                    self.assertTrue(ap["ok"], msg=ap)
                    self.assertGreaterEqual(ap["applied"], 1)
                    time.sleep(0.2)

                    snap3 = ctl.cmd_snapshot()
                    self.assertTrue(
                        any(c["sourceNodeName"] == src["nodeName"] and c["destNodeName"] == created_bus_name for c in snap3["cables"])
                    )
                    dl = ctl.cmd_delete_scene("QA Scene")
                    self.assertTrue(dl["ok"])
            finally:
                if created_bus_name:
                    ctl.cmd_remove_bus(created_bus_name)
                if old_xdg is None:
                    os.environ.pop("XDG_STATE_HOME", None)
                else:
                    os.environ["XDG_STATE_HOME"] = old_xdg


if __name__ == "__main__":
    unittest.main(verbosity=2)
