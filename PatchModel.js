.pragma library

// Pure JS helpers for Patchbay: sanitization, geometry, hit-testing, and formatting.

function sanitizeText(raw, maxLen) {
  var limit = (typeof maxLen === "number" && maxLen > 0) ? Math.floor(maxLen) : 80
  var s = String(raw === undefined || raw === null ? "" : raw)
  // Strip control characters and collapse whitespace
  s = s.replace(/[\u0000-\u001F\u007F]/g, " ")
  // Neutralize HTML/QML rich-text markup characters defensively
  s = s.replace(/[<>]/g, "")
  s = s.replace(/\s+/g, " ").trim()
  if (s.length > limit) {
    s = s.slice(0, Math.max(1, limit - 1)).trim() + "…"
  }
  return s
}

function validateSceneName(raw) {
  var cleaned = sanitizeText(raw, 40)
  cleaned = cleaned.replace(/[^\w\s\-+().&]/g, "").replace(/\s+/g, " ").trim()
  return cleaned
}

function formatChannels(count) {
  var n = Math.max(1, Math.min(32, Math.floor(Number(count) || 2)))
  return n + "ch"
}

function formatVolumePercent(vol) {
  var v = Number(vol)
  if (!isFinite(v) || v < 0) v = 0
  if (v > 1.5) v = 1.5
  return Math.round(v * 100) + "%"
}

function clampVolume(vol) {
  var v = Number(vol)
  if (!isFinite(v) || v < 0) return 0
  if (v > 1.5) return 1.5
  return Math.round(v * 100) / 100
}

// Compute a physically pleasing cubic Bezier catenary between (x1, y1) and (x2, y2).
function cableBezier(x1, y1, x2, y2, sagBoost) {
  var dx = x2 - x1
  var dy = y2 - y1
  var span = Math.abs(dx)
  var reach = Math.max(36, span * 0.42)
  var sag = 18 + Math.min(44, Math.abs(dy) * 0.16 + span * 0.08) + (Number(sagBoost) || 0)
  var dir = dx >= 0 ? 1 : -1
  return {
    x1: x1,
    y1: y1,
    cx1: x1 + dir * reach,
    cy1: y1 + sag,
    cx2: x2 - dir * reach,
    cy2: y2 + sag,
    x2: x2,
    y2: y2
  }
}

// Evaluate cubic Bezier at parameter t in [0, 1].
function evalBezier(b, t) {
  var u = 1 - t
  var tt = t * t
  var uu = u * u
  var uuu = uu * u
  var ttt = tt * t
  return {
    x: uuu * b.x1 + 3 * uu * t * b.cx1 + 3 * u * tt * b.cx2 + ttt * b.x2,
    y: uuu * b.y1 + 3 * uu * t * b.cy1 + 3 * u * tt * b.cy2 + ttt * b.y2
  }
}

// Distance from point (px, py) to sampled cubic Bezier curve.
function distanceToBezier(px, py, b, samples) {
  var steps = Math.max(8, Math.floor(Number(samples) || 20))
  var best = 1e9
  for (var i = 0; i <= steps; i++) {
    var pt = evalBezier(b, i / steps)
    var ddx = px - pt.x
    var ddy = py - pt.y
    var d = Math.sqrt(ddx * ddx + ddy * ddy)
    if (d < best) best = d
  }
  return best
}

// Pick nearest cable within hitRadius, returning index or -1.
function hitTestCables(px, py, geometries, hitRadius) {
  var radius = Number(hitRadius) || 12
  var bestIdx = -1
  var bestDist = radius
  for (var i = 0; i < geometries.length; i++) {
    var d = distanceToBezier(px, py, geometries[i].bezier, 22)
    if (d <= bestDist) {
      bestDist = d
      bestIdx = i
    }
  }
  return bestIdx
}

// Check if sourceKey and destKey are currently patched.
function findCable(cables, sourceKey, destKey) {
  if (!cables || !sourceKey || !destKey) return null
  for (var i = 0; i < cables.length; i++) {
    var c = cables[i]
    if (c && c.sourceKey === sourceKey && c.destKey === destKey) return c
  }
  return null
}

// Prevent patching a virtual bus monitor directly into its own input (feedback loop).
function canPatch(sourceNode, destNode) {
  if (!sourceNode || !destNode) return false
  if (sourceNode.nodeId && destNode.nodeId && sourceNode.nodeId === destNode.nodeId) return false
  if (sourceNode.nodeName && destNode.nodeName && sourceNode.nodeName === destNode.nodeName) return false
  if (!sourceNode.ports || !destNode.ports || sourceNode.ports.length === 0 || destNode.ports.length === 0) return false
  return true
}

function nodeIcon(node) {
  if (!node) return "󱡬"
  var role = String(node.role || "")
  var name = String((node.label || "") + " " + (node.nodeName || "")).toLowerCase()
  if (role === "bus") return "󰴽"
  if (role === "app-out" || role === "app-in") return "󰣆"
  if (role === "mic") return node.muted ? "󰍭" : "󰍬"
  if (name.indexOf("bluetooth") >= 0 || name.indexOf("bluez") >= 0 || name.indexOf("airpod") >= 0) return "󰂯"
  if (name.indexOf("headphone") >= 0 || name.indexOf("headset") >= 0 || name.indexOf("ear") >= 0) return "󰋋"
  if (name.indexOf("hdmi") >= 0 || name.indexOf("displayport") >= 0 || name.indexOf("digital") >= 0) return "󰤽"
  if (role === "sink" || role === "monitor") return node.muted ? "󰖁" : "󰓃"
  return "󱡬"
}
