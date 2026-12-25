#!/usr/bin/env python3
"""PipeWire graph inspection, stereo cable patching, virtual bus & scene controller for Omarchy Patchbay.

Zero external dependencies beyond Python 3 stdlib and standard Omarchy/PipeWire CLIs
(`pw-dump`, `pw-link`, `pactl`, `wpctl`).
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

BUS_PREFIX = "patchbay_bus_"
MAX_NODES = 48
MAX_SCENES = 24
MAX_STR = 96
MAX_SCENE_BYTES = 131072


def sanitize_text(value: Any, max_len: int = MAX_STR) -> str:
    s = "" if value is None else str(value)
    s = re.sub(r"[\x00-\x1f\x7f]", " ", s)
    s = s.replace("<", "").replace(">", "")
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > max_len:
        s = s[: max(1, max_len - 1)].rstrip() + "…"
    return s


def slugify_bus(name: str) -> str:
    clean = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
    if not clean:
        clean = f"bus_{int(time.time()) % 10000}"
    return clean[:32]


def state_dir() -> Path:
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return Path(base) / "omarchy" / "patchbay"


def scenes_path() -> Path:
    return state_dir() / "scenes.json"


def run_cmd(args: list[str], timeout: float = 4.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout, proc.stderr
    except FileNotFoundError:
        return 127, "", f"command not found: {args[0]}"
    except subprocess.TimeoutExpired:
        return 124, "", f"command timed out: {args[0]}"


def load_scenes() -> list[dict[str, Any]]:
    path = scenes_path()
    if not path.is_file():
        return []
    try:
        raw = path.read_bytes()
        if len(raw) > MAX_SCENE_BYTES:
            return []
        parsed = json.loads(raw.decode("utf-8"))
        if not isinstance(parsed, dict):
            return []
        scenes = parsed.get("scenes", [])
        if not isinstance(scenes, list):
            return []
        out: list[dict[str, Any]] = []
        for item in scenes[:MAX_SCENES]:
            if not isinstance(item, dict):
                continue
            name = sanitize_text(item.get("name"), 40)
            if not name:
                continue
            buses = []
            for b in (item.get("buses") or [])[:12]:
                if isinstance(b, dict):
                    bname = sanitize_text(b.get("nodeName"), 64)
                    blabel = sanitize_text(b.get("label"), 48)
                    if bname.startswith(BUS_PREFIX):
                        buses.append({"nodeName": bname, "label": blabel or bname})
            cables = []
            for c in (item.get("cables") or [])[:64]:
                if isinstance(c, dict):
                    sn = sanitize_text(c.get("sourceNodeName"), 96)
                    dn = sanitize_text(c.get("destNodeName"), 96)
                    if sn and dn:
                        cables.append({
                            "sourceNodeName": sn,
                            "destNodeName": dn,
                            "sourceRole": sanitize_text(c.get("sourceRole"), 24),
                            "destRole": sanitize_text(c.get("destRole"), 24),
                        })
            out.append({"name": name, "buses": buses, "cables": cables})
        return out
    except Exception:
        return []


def write_scenes(scenes: list[dict[str, Any]]) -> None:
    d = state_dir()
    d.mkdir(parents=True, exist_ok=True)
    payload = json.dumps({"version": 1, "scenes": scenes[:MAX_SCENES]}, indent=2)
    fd, tmp_name = tempfile.mkstemp(prefix="scenes-", suffix=".tmp", dir=str(d))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(payload)
        os.replace(tmp_name, scenes_path())
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def parse_wpctl_defaults_and_volumes() -> tuple[int | None, int | None, dict[int, tuple[float, bool]]]:
    rc, out, _ = run_cmd(["wpctl", "status", "-k"])
    if rc != 0:
        rc, out, _ = run_cmd(["wpctl", "status"])
    if rc != 0:
        return None, None, {}

    default_sink: int | None = None
    default_source: int | None = None
    volumes: dict[int, tuple[float, bool]] = {}
    section = ""
    in_audio = False

    for line in out.splitlines():
        if line.startswith("Audio"):
            in_audio = True
            continue
        if line.startswith("Video") or line.startswith("Settings"):
            in_audio = False
            continue
        if not in_audio:
            continue
        if "Sinks:" in line:
            section = "sinks"
            continue
        if "Sources:" in line:
            section = "sources"
            continue
        if "Streams:" in line:
            section = "streams"
            continue
        if "Devices:" in line or "Filters:" in line:
            section = "other"
            continue

        m = re.search(r"(\*)?\s+(\d+)\.\s+(.+?)(?:\s+\[vol:\s*([0-9.]+)(\s+MUTED)?\])?$", line)
        if m:
            is_def = bool(m.group(1))
            nid = int(m.group(2))
            if is_def and section == "sinks":
                default_sink = nid
            elif is_def and section == "sources":
                default_source = nid
            if m.group(4):
                try:
                    vol = float(m.group(4))
                except ValueError:
                    vol = 1.0
                muted = bool(m.group(5))
                volumes[nid] = (vol, muted)

    return default_sink, default_source, volumes


def parse_pactl_null_sinks() -> dict[str, int]:
    """Return mapping of sink_name -> pulse module_id for Patchbay-owned null sinks."""
    rc, out, _ = run_cmd(["pactl", "list", "short", "modules"])
    if rc != 0:
        return {}
    result: dict[str, int] = {}
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        mod_id_str, mod_name, args = parts[0], parts[1], parts[2]
        if mod_name != "module-null-sink":
            continue
        m = re.search(r"sink_name=([^\s]+)", args)
        if m and m.group(1).startswith(BUS_PREFIX):
            try:
                result[m.group(1)] = int(mod_id_str)
            except ValueError:
                pass
    return result


def channel_rank(port_name: str, channel: str) -> tuple[int, str]:
    order = {"FL": 0, "MONO": 0, "AUX0": 0, "FR": 1, "AUX1": 1, "FC": 2, "LFE": 3, "RL": 4, "RR": 5}
    ch = (channel or "").upper()
    if ch in order:
        return (order[ch], port_name)
    for k, idx in order.items():
        if port_name.upper().endswith("_" + k) or port_name.upper().endswith(k):
            return (idx, port_name)
    return (99, port_name)


def clean_device_label(raw: str) -> str:
    label = sanitize_text(raw, 48)
    # Trim verbose hardware prefixes so studio bay cards stay scannable
    for prefix in ("Built-in Audio ", "Family 17h/19h HD Audio Controller "):
        if label.startswith(prefix) and len(label) > len(prefix) + 3:
            label = label[len(prefix):]
    return label


def should_hide_node(node_name: str, media_class: str) -> bool:
    low = node_name.lower()
    if low in ("quickshell", "omarchy-shell") or low.startswith("omarchy_speaker_tuning"):
        return True
    if low.startswith("midi-bridge") or low.startswith("bluez_midi"):
        return True
    if "Video" in media_class or "Midi" in media_class:
        return True
    return False


def build_graph_from_dump(
    dump_objects: list[dict[str, Any]],
    default_sink: int | None = None,
    default_source: int | None = None,
    volumes: dict[int, tuple[float, bool]] | None = None,
    bus_modules: dict[str, int] | None = None,
    show_hardware_monitors: bool = False,
) -> dict[str, Any]:
    volumes = volumes or {}
    bus_modules = bus_modules or {}

    nodes_by_id: dict[int, dict[str, Any]] = {}
    ports_by_node: dict[int, dict[str, list[dict[str, Any]]]] = {}
    ports_by_id: dict[int, dict[str, Any]] = {}
    links: list[dict[str, Any]] = []

    for obj in dump_objects:
        otype = obj.get("type")
        oid = obj.get("id")
        if not isinstance(oid, int):
            continue
        if otype == "PipeWire:Interface:Node":
            nodes_by_id[oid] = obj
        elif otype == "PipeWire:Interface:Port":
            ports_by_id[oid] = obj
            info = obj.get("info") or {}
            props = info.get("props") or {}
            nid = props.get("node.id")
            direction = info.get("direction")
            if isinstance(nid, int) and direction in ("input", "output"):
                p_name = str(props.get("port.name") or "")
                ch = str(props.get("audio.channel") or "")
                ports_by_node.setdefault(nid, {"input": [], "output": []})[direction].append({
                    "id": oid,
                    "portName": p_name,
                    "channel": ch,
                })
        elif otype == "PipeWire:Interface:Link":
            links.append(obj)

    sources: list[dict[str, Any]] = []
    destinations: list[dict[str, Any]] = []
    buses: list[dict[str, Any]] = []

    # Map port_id -> (side, key)
    out_port_owner: dict[int, str] = {}
    in_port_owner: dict[int, str] = {}
    source_map: dict[str, dict[str, Any]] = {}
    dest_map: dict[str, dict[str, Any]] = {}

    for nid, nobj in nodes_by_id.items():
        info = nobj.get("info") or {}
        props = info.get("props") or {}
        mc = str(props.get("media.class") or "")
        if not mc:
            continue
        node_name = str(props.get("node.name") or "")
        if not node_name or should_hide_node(node_name, mc):
            continue
        if not (mc.startswith("Audio/") or mc.startswith("Stream/")):
            continue

        is_bus = node_name.startswith(BUS_PREFIX)
        raw_desc = (
            props.get("node.description")
            or props.get("application.name")
            or props.get("node.nick")
            or node_name
        )
        media_name = sanitize_text(props.get("media.name"), 36)
        label = clean_device_label(raw_desc)
        if media_name and media_name.lower() not in label.lower() and mc.startswith("Stream/"):
            # Keep helpful stream subtitle without duplicating app name
            subtitle = media_name
        else:
            subtitle = ""

        state = str(info.get("state") or "idle").lower()
        vol, muted = volumes.get(nid, (1.0, False))

        # Fallback: extract mute/volume from pw-dump Props params if wpctl didn't list stream
        if nid not in volumes:
            params = (info.get("params") or {}).get("Props") or []
            for p in params:
                if isinstance(p, dict):
                    if "mute" in p:
                        muted = bool(p["mute"])
                    cvols = p.get("channelVolumes")
                    if isinstance(cvols, list) and cvols:
                        try:
                            # PipeWire stores cubic volume; cube-root matches wpctl perceptual scale
                            avg = sum(float(x) for x in cvols) / len(cvols)
                            vol = round(max(0.0, avg) ** (1.0 / 3.0), 2)
                        except (TypeError, ValueError):
                            pass

        nports = ports_by_node.get(nid, {"input": [], "output": []})
        out_ports = sorted(nports["output"], key=lambda x: channel_rank(x["portName"], x["channel"]))
        in_ports = sorted(nports["input"], key=lambda x: channel_rank(x["portName"], x["channel"]))

        out_full = [f"{node_name}:{p['portName']}" for p in out_ports if p["portName"]]
        in_full = [f"{node_name}:{p['portName']}" for p in in_ports if p["portName"]]

        if is_bus:
            buses.append({
                "nodeId": nid,
                "nodeName": sanitize_text(node_name, 64),
                "label": label,
                "moduleId": bus_modules.get(node_name, -1),
            })

        # Classify into Source bay (left) and/or Destination bay (right)
        if mc == "Stream/Output/Audio" and out_full:
            key = f"src:{nid}"
            item = {
                "key": key,
                "nodeId": nid,
                "nodeName": sanitize_text(node_name, 96),
                "label": label,
                "subtitle": subtitle,
                "role": "app-out",
                "state": state,
                "channels": len(out_full),
                "volume": round(vol, 2),
                "muted": muted,
                "isDefault": False,
                "isBus": False,
                "moduleId": -1,
                "ports": out_full,
            }
            sources.append(item)
            source_map[key] = item
            for p in out_ports:
                out_port_owner[p["id"]] = key

        elif mc in ("Audio/Source", "Audio/Source/Virtual") and out_full:
            key = f"src:{nid}"
            item = {
                "key": key,
                "nodeId": nid,
                "nodeName": sanitize_text(node_name, 96),
                "label": label,
                "subtitle": subtitle,
                "role": "bus" if is_bus else "mic",
                "state": state,
                "channels": len(out_full),
                "volume": round(vol, 2),
                "muted": muted,
                "isDefault": nid == default_source,
                "isBus": is_bus,
                "moduleId": bus_modules.get(node_name, -1) if is_bus else -1,
                "ports": out_full,
            }
            sources.append(item)
            source_map[key] = item
            for p in out_ports:
                out_port_owner[p["id"]] = key

        elif mc in ("Audio/Sink", "Audio/Duplex"):
            if in_full:
                dkey = f"dst:{nid}"
                ditem = {
                    "key": dkey,
                    "nodeId": nid,
                    "nodeName": sanitize_text(node_name, 96),
                    "label": label,
                    "subtitle": "Bus In" if is_bus else subtitle,
                    "role": "bus" if is_bus else "sink",
                    "state": state,
                    "channels": len(in_full),
                    "volume": round(vol, 2),
                    "muted": muted,
                    "isDefault": nid == default_sink,
                    "isBus": is_bus,
                    "moduleId": bus_modules.get(node_name, -1) if is_bus else -1,
                    "ports": in_full,
                }
                destinations.append(ditem)
                dest_map[dkey] = ditem
                for p in in_ports:
                    in_port_owner[p["id"]] = dkey

            # Virtual buses ALWAYS expose their monitor output in Sources so you can route bus -> headphones/mic.
            # Hardware sinks expose their monitor output when show_hardware_monitors is enabled.
            if out_full and (is_bus or show_hardware_monitors):
                skey = f"mon:{nid}"
                sitem = {
                    "key": skey,
                    "nodeId": nid,
                    "nodeName": sanitize_text(node_name, 96),
                    "label": label if is_bus else f"{label} (Mon)",
                    "subtitle": "Bus Out" if is_bus else "Monitor",
                    "role": "bus" if is_bus else "monitor",
                    "state": state,
                    "channels": len(out_full),
                    "volume": round(vol, 2),
                    "muted": muted,
                    "isDefault": False,
                    "isBus": is_bus,
                    "moduleId": bus_modules.get(node_name, -1) if is_bus else -1,
                    "ports": out_full,
                }
                sources.append(sitem)
                source_map[skey] = sitem
                for p in out_ports:
                    out_port_owner[p["id"]] = skey

        elif mc == "Stream/Input/Audio" and in_full:
            dkey = f"dst:{nid}"
            ditem = {
                "key": dkey,
                "nodeId": nid,
                "nodeName": sanitize_text(node_name, 96),
                "label": label,
                "subtitle": subtitle,
                "role": "app-in",
                "state": state,
                "channels": len(in_full),
                "volume": round(vol, 2),
                "muted": muted,
                "isDefault": False,
                "isBus": False,
                "moduleId": -1,
                "ports": in_full,
            }
            destinations.append(ditem)
            dest_map[dkey] = ditem
            for p in in_ports:
                in_port_owner[p["id"]] = dkey

    # Sort deterministically: live apps first, then mics, then buses, then monitors; defaults first on right
    src_rank = {"app-out": 0, "mic": 1, "bus": 2, "monitor": 3}
    dst_rank = {"sink": 0, "app-in": 1, "bus": 2}
    sources.sort(key=lambda x: (src_rank.get(x["role"], 9), 0 if x["state"] == "running" else 1, 0 if x["isDefault"] else 1, x["label"].lower()))
    destinations.sort(key=lambda x: (dst_rank.get(x["role"], 9), 0 if x["isDefault"] else 1, x["label"].lower()))

    sources = sources[:MAX_NODES]
    destinations = destinations[:MAX_NODES]
    valid_src = {s["key"] for s in sources}
    valid_dst = {d["key"] for d in destinations}

    # Aggregate raw mono PipeWire links into stereo-bundled cables
    cable_buckets: dict[tuple[str, str], dict[str, Any]] = {}
    for lobj in links:
        linfo = lobj.get("info") or {}
        out_pid = linfo.get("output-port-id")
        in_pid = linfo.get("input-port-id")
        skey = out_port_owner.get(out_pid)
        dkey = in_port_owner.get(in_pid)
        if not skey or not dkey or skey not in valid_src or dkey not in valid_dst:
            continue
        pair = (skey, dkey)
        bucket = cable_buckets.get(pair)
        lstate = str(linfo.get("state") or "active").lower()
        if bucket is None:
            snode = source_map[skey]
            dnode = dest_map[dkey]
            bucket = {
                "id": f"{skey}->{dkey}",
                "sourceKey": skey,
                "destKey": dkey,
                "sourceNodeName": snode["nodeName"],
                "destNodeName": dnode["nodeName"],
                "sourceLabel": snode["label"],
                "destLabel": dnode["label"],
                "sourceRole": snode["role"],
                "destRole": dnode["role"],
                "active": lstate == "active" and (snode["state"] == "running" or dnode["state"] == "running"),
                "channelCount": 0,
                "linkIds": [],
            }
            cable_buckets[pair] = bucket
        bucket["channelCount"] += 1
        bucket["linkIds"].append(lobj["id"])
        if lstate == "active" and (source_map[skey]["state"] == "running" or dest_map[dkey]["state"] == "running"):
            bucket["active"] = True

    cables = sorted(cable_buckets.values(), key=lambda c: (c["sourceKey"], c["destKey"]))

    return {
        "ok": True,
        "pipewireReady": True,
        "previewMode": False,
        "sources": sources,
        "destinations": destinations,
        "cables": cables,
        "buses": buses,
        "scenes": load_scenes(),
        "defaultSinkId": default_sink,
        "defaultSourceId": default_source,
    }


def pair_ports(src_ports: list[str], dst_ports: list[str]) -> list[tuple[str, str]]:
    """Pair output ports to input ports cleanly (stereo 1:1, mono->stereo fan-out, stereo->mono fold)."""
    if not src_ports or not dst_ports:
        return []
    if len(src_ports) == 1 and len(dst_ports) >= 2:
        return [(src_ports[0], dst_ports[0]), (src_ports[0], dst_ports[1])]
    if len(src_ports) >= 2 and len(dst_ports) == 1:
        return [(src_ports[0], dst_ports[0]), (src_ports[1], dst_ports[0])]
    count = min(len(src_ports), len(dst_ports))
    return [(src_ports[i], dst_ports[i]) for i in range(count)]


def cmd_snapshot(show_monitors: bool = False) -> dict[str, Any]:
    rc, out, err = run_cmd(["pw-dump"], timeout=4.0)
    if rc != 0:
        return {
            "ok": False,
            "pipewireReady": False,
            "previewMode": False,
            "error": sanitize_text(err or "pw-dump failed", 140),
            "sources": [],
            "destinations": [],
            "cables": [],
            "buses": [],
            "scenes": load_scenes(),
        }
    try:
        dump = json.loads(out)
    except json.JSONDecodeError as exc:
        return {
            "ok": False,
            "pipewireReady": False,
            "previewMode": False,
            "error": sanitize_text(f"invalid pw-dump json: {exc}", 140),
            "sources": [],
            "destinations": [],
            "cables": [],
            "buses": [],
            "scenes": load_scenes(),
        }
    dsink, dsrc, vols = parse_wpctl_defaults_and_volumes()
    bus_mods = parse_pactl_null_sinks()
    return build_graph_from_dump(
        dump,
        default_sink=dsink,
        default_source=dsrc,
        volumes=vols,
        bus_modules=bus_mods,
        show_hardware_monitors=show_monitors,
    )


def cmd_link(src_ports: list[str], dst_ports: list[str], unlink: bool = False) -> dict[str, Any]:
    pairs = pair_ports(src_ports, dst_ports)
    if not pairs:
        return {"ok": False, "error": "No matching ports to patch"}
    errors = []
    changed = 0
    for sp, dp in pairs:
        args = ["pw-link", "-d", sp, dp] if unlink else ["pw-link", sp, dp]
        rc, _, err = run_cmd(args, timeout=3.0)
        if rc == 0:
            changed += 1
        elif "File exists" in err and not unlink:
            changed += 1
        else:
            errors.append(sanitize_text(err or f"exit {rc}", 80))
    if changed == 0 and errors:
        return {"ok": False, "error": errors[0]}
    return {"ok": True, "changed": changed}


def cmd_volume(node_id: int, vol: float) -> dict[str, Any]:
    clamped = max(0.0, min(1.5, float(vol)))
    rc, _, err = run_cmd(["wpctl", "set-volume", str(int(node_id)), f"{clamped:.2f}"], timeout=2.0)
    return {"ok": rc == 0, "volume": round(clamped, 2), "error": sanitize_text(err, 100) if rc != 0 else ""}


def cmd_mute(node_id: int) -> dict[str, Any]:
    rc, _, err = run_cmd(["wpctl", "set-mute", str(int(node_id)), "toggle"], timeout=2.0)
    return {"ok": rc == 0, "error": sanitize_text(err, 100) if rc != 0 else ""}


def cmd_create_bus(label_raw: str = "") -> dict[str, Any]:
    existing = parse_pactl_null_sinks()
    label = sanitize_text(label_raw, 36)
    if not label:
        idx = 1
        while f"{BUS_PREFIX}bus_{idx}" in existing:
            idx += 1
        label = f"Studio Bus {idx}"
    sink_name = f"{BUS_PREFIX}{slugify_bus(label)}"
    if sink_name in existing:
        sink_name = f"{sink_name}_{len(existing) + 1}"
    # pactl sink_properties uses escaped spaces or underscores cleanly via quotes
    safe_desc = re.sub(r'["\'`\\$]', "", label).strip() or "Studio Bus"
    rc, out, err = run_cmd([
        "pactl",
        "load-module",
        "module-null-sink",
        f"sink_name={sink_name}",
        f'sink_properties=device.description="{safe_desc}"',
    ], timeout=3.0)
    if rc != 0:
        return {"ok": False, "error": sanitize_text(err or "Failed to create virtual bus", 120)}
    return {
        "ok": True,
        "moduleId": int(out.strip()) if out.strip().isdigit() else -1,
        "nodeName": sink_name,
        "label": safe_desc,
    }


def cmd_remove_bus(identifier: str) -> dict[str, Any]:
    existing = parse_pactl_null_sinks()
    target_mod: int | None = None
    target_name: str = ""
    if identifier.isdigit():
        mod_val = int(identifier)
        for name, mid in existing.items():
            if mid == mod_val:
                target_mod = mid
                target_name = name
                break
    elif identifier.startswith(BUS_PREFIX) and identifier in existing:
        target_mod = existing[identifier]
        target_name = identifier

    if target_mod is None:
        return {"ok": False, "error": "Refusing to remove: not a Patchbay-owned virtual bus"}
    rc, _, err = run_cmd(["pactl", "unload-module", str(target_mod)], timeout=3.0)
    if rc != 0:
        return {"ok": False, "error": sanitize_text(err or "Failed to remove bus", 120)}
    return {"ok": True, "removed": target_name, "moduleId": target_mod}


def cmd_save_scene(name_raw: str) -> dict[str, Any]:
    name = sanitize_text(name_raw, 40)
    name = re.sub(r"[^\w\s\-+().&]", "", name).strip()
    if not name:
        return {"ok": False, "error": "Scene name cannot be empty"}
    snap = cmd_snapshot(show_monitors=True)
    if not snap.get("ok"):
        return {"ok": False, "error": snap.get("error", "Cannot read PipeWire graph")}
    entry = {
        "name": name,
        "buses": [{"nodeName": b["nodeName"], "label": b["label"]} for b in snap["buses"]],
        "cables": [
            {
                "sourceNodeName": c["sourceNodeName"],
                "destNodeName": c["destNodeName"],
                "sourceRole": c["sourceRole"],
                "destRole": c["destRole"],
            }
            for c in snap["cables"]
        ],
    }
    scenes = [s for s in load_scenes() if s["name"].lower() != name.lower()]
    scenes.insert(0, entry)
    write_scenes(scenes)
    return {"ok": True, "scene": entry, "scenes": load_scenes()}


def cmd_apply_scene(name_raw: str) -> dict[str, Any]:
    name = sanitize_text(name_raw, 40)
    scenes = load_scenes()
    scene = next((s for s in scenes if s["name"].lower() == name.lower()), None)
    if not scene:
        return {"ok": False, "error": f"Scene not found: {name}"}

    existing_buses = parse_pactl_null_sinks()
    created_buses = 0
    for b in scene.get("buses", []):
        bname = b.get("nodeName", "")
        if bname.startswith(BUS_PREFIX) and bname not in existing_buses:
            safe_desc = re.sub(r'["\'`\\$]', "", b.get("label") or bname)
            rc, _, _ = run_cmd([
                "pactl",
                "load-module",
                "module-null-sink",
                f"sink_name={bname}",
                f'sink_properties=device.description="{safe_desc}"',
            ], timeout=3.0)
            if rc == 0:
                created_buses += 1
    if created_buses:
        time.sleep(0.25)

    snap = cmd_snapshot(show_monitors=True)
    src_by_name = {s["nodeName"]: s for s in snap.get("sources", [])}
    dst_by_name = {d["nodeName"]: d for d in snap.get("destinations", [])}

    applied = 0
    skipped = 0
    for c in scene.get("cables", []):
        snode = src_by_name.get(c["sourceNodeName"])
        dnode = dst_by_name.get(c["destNodeName"])
        if not snode or not dnode:
            skipped += 1
            continue
        res = cmd_link(snode["ports"], dnode["ports"], unlink=False)
        if res.get("ok"):
            applied += 1
        else:
            skipped += 1
    return {"ok": True, "name": scene["name"], "applied": applied, "skipped": skipped, "createdBuses": created_buses}


def cmd_delete_scene(name_raw: str) -> dict[str, Any]:
    name = sanitize_text(name_raw, 40)
    scenes = load_scenes()
    kept = [s for s in scenes if s["name"].lower() != name.lower()]
    if len(kept) == len(scenes):
        return {"ok": False, "error": f"Scene not found: {name}"}
    write_scenes(kept)
    return {"ok": True, "deleted": name, "scenes": kept}


def demo_snapshot() -> dict[str, Any]:
    """Clearly flagged preview graph used only for visual QA screenshots and --demo testing."""
    return {
        "ok": True,
        "pipewireReady": True,
        "previewMode": True,
        "sources": [
            {
                "key": "src:101", "nodeId": 101, "nodeName": "spotify",
                "label": "Spotify", "subtitle": "Midnight City",
                "role": "app-out", "state": "running", "channels": 2,
                "volume": 0.78, "muted": False, "isDefault": False, "isBus": False, "moduleId": -1,
                "ports": ["spotify:output_FL", "spotify:output_FR"],
            },
            {
                "key": "src:102", "nodeId": 102, "nodeName": "chromium_meet",
                "label": "Chromium", "subtitle": "Studio Call",
                "role": "app-out", "state": "running", "channels": 2,
                "volume": 0.92, "muted": False, "isDefault": False, "isBus": False, "moduleId": -1,
                "ports": ["chromium_meet:output_FL", "chromium_meet:output_FR"],
            },
            {
                "key": "src:103", "nodeId": 103, "nodeName": "alsa_input.mic",
                "label": "Internal Microphone", "subtitle": "",
                "role": "mic", "state": "running", "channels": 2,
                "volume": 0.94, "muted": False, "isDefault": True, "isBus": False, "moduleId": -1,
                "ports": ["alsa_input.mic:capture_FL", "alsa_input.mic:capture_FR"],
            },
            {
                "key": "mon:104", "nodeId": 104, "nodeName": "patchbay_bus_call_mix",
                "label": "Call Mix Bus", "subtitle": "Bus Out",
                "role": "bus", "state": "idle", "channels": 2,
                "volume": 1.0, "muted": False, "isDefault": False, "isBus": True, "moduleId": 9001,
                "ports": ["patchbay_bus_call_mix:monitor_FL", "patchbay_bus_call_mix:monitor_FR"],
            },
        ],
        "destinations": [
            {
                "key": "dst:201", "nodeId": 201, "nodeName": "alsa_output.headphones",
                "label": "Headphone Jack", "subtitle": "",
                "role": "sink", "state": "running", "channels": 2,
                "volume": 0.85, "muted": False, "isDefault": True, "isBus": False, "moduleId": -1,
                "ports": ["alsa_output.headphones:playback_FL", "alsa_output.headphones:playback_FR"],
            },
            {
                "key": "dst:202", "nodeId": 202, "nodeName": "alsa_output.speakers",
                "label": "Internal Speakers", "subtitle": "",
                "role": "sink", "state": "idle", "channels": 2,
                "volume": 0.45, "muted": False, "isDefault": False, "isBus": False, "moduleId": -1,
                "ports": ["alsa_output.speakers:playback_FL", "alsa_output.speakers:playback_FR"],
            },
            {
                "key": "dst:203", "nodeId": 203, "nodeName": "obs_capture",
                "label": "OBS Studio", "subtitle": "Desktop Bus",
                "role": "app-in", "state": "running", "channels": 2,
                "volume": 1.0, "muted": False, "isDefault": False, "isBus": False, "moduleId": -1,
                "ports": ["obs_capture:input_FL", "obs_capture:input_FR"],
            },
            {
                "key": "dst:104", "nodeId": 104, "nodeName": "patchbay_bus_call_mix",
                "label": "Call Mix Bus", "subtitle": "Bus In",
                "role": "bus", "state": "running", "channels": 2,
                "volume": 1.0, "muted": False, "isDefault": False, "isBus": True, "moduleId": 9001,
                "ports": ["patchbay_bus_call_mix:playback_FL", "patchbay_bus_call_mix:playback_FR"],
            },
        ],
        "cables": [
            {
                "id": "src:101->dst:201", "sourceKey": "src:101", "destKey": "dst:201",
                "sourceNodeName": "spotify", "destNodeName": "alsa_output.headphones",
                "sourceLabel": "Spotify", "destLabel": "Headphone Jack",
                "sourceRole": "app-out", "destRole": "sink", "active": True, "channelCount": 2, "linkIds": [1, 2],
            },
            {
                "id": "src:101->dst:203", "sourceKey": "src:101", "destKey": "dst:203",
                "sourceNodeName": "spotify", "destNodeName": "obs_capture",
                "sourceLabel": "Spotify", "destLabel": "OBS Studio",
                "sourceRole": "app-out", "destRole": "app-in", "active": True, "channelCount": 2, "linkIds": [3, 4],
            },
            {
                "id": "src:102->dst:201", "sourceKey": "src:102", "destKey": "dst:201",
                "sourceNodeName": "chromium_meet", "destNodeName": "alsa_output.headphones",
                "sourceLabel": "Chromium", "destLabel": "Headphone Jack",
                "sourceRole": "app-out", "destRole": "sink", "active": True, "channelCount": 2, "linkIds": [5, 6],
            },
            {
                "id": "src:103->dst:104", "sourceKey": "src:103", "destKey": "dst:104",
                "sourceNodeName": "alsa_input.mic", "destNodeName": "patchbay_bus_call_mix",
                "sourceLabel": "Internal Microphone", "destLabel": "Call Mix Bus",
                "sourceRole": "mic", "destRole": "bus", "active": True, "channelCount": 2, "linkIds": [7, 8],
            },
        ],
        "buses": [{"nodeId": 104, "nodeName": "patchbay_bus_call_mix", "label": "Call Mix Bus", "moduleId": 9001}],
        "scenes": [
            {"name": "Stream Split", "buses": [{"nodeName": "patchbay_bus_call_mix", "label": "Call Mix Bus"}], "cables": [{}, {}, {}, {}]},
            {"name": "Solo Headphones", "buses": [], "cables": [{}, {}]},
        ],
        "defaultSinkId": 201,
        "defaultSourceId": 103,
    }


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(json.dumps({"ok": False, "error": "missing command"}))
        return 2

    cmd = argv[1]
    try:
        if cmd == "snapshot":
            show_mon = "--monitors" in argv[2:]
            result = cmd_snapshot(show_monitors=show_mon)
        elif cmd == "demo-snapshot":
            result = demo_snapshot()
        elif cmd in ("link", "unlink"):
            if len(argv) < 4:
                result = {"ok": False, "error": "missing port lists"}
            else:
                sp = json.loads(argv[2])
                dp = json.loads(argv[3])
                result = cmd_link(sp, dp, unlink=(cmd == "unlink"))
        elif cmd == "volume":
            result = cmd_volume(int(argv[2]), float(argv[3]))
        elif cmd == "mute":
            result = cmd_mute(int(argv[2]))
        elif cmd == "create-bus":
            label = argv[2] if len(argv) >= 3 else ""
            result = cmd_create_bus(label)
        elif cmd == "remove-bus":
            result = cmd_remove_bus(argv[2] if len(argv) >= 3 else "")
        elif cmd == "save-scene":
            result = cmd_save_scene(argv[2] if len(argv) >= 3 else "")
        elif cmd == "apply-scene":
            result = cmd_apply_scene(argv[2] if len(argv) >= 3 else "")
        elif cmd == "delete-scene":
            result = cmd_delete_scene(argv[2] if len(argv) >= 3 else "")
        else:
            result = {"ok": False, "error": f"unknown command: {sanitize_text(cmd, 32)}"}
    except Exception as exc:
        result = {"ok": False, "error": sanitize_text(str(exc), 140)}

    print(json.dumps(result, ensure_ascii=False))
    return 0 if result.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
