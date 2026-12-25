import QtQuick
import qs.Commons
import qs.Commons as Commons
import "PatchModel.js" as Model

// High-DPI Patch Well canvas drawing the recessed instrument channel,
// precision dot grid, catenary-draped patch cables with grounded shadows,
// directional signal comet pulses, hover unplug pill, and live drag/armed preview cord.
Item {
  id: root

  property real wellX: 0
  property real wellWidth: 160
  property bool isLightTheme: false
  property var cables: []          // [{ id, sourceKey, destKey, x1, y1, x2, y2, color, active, channelCount, sourceLabel, destLabel }]
  property bool hasPreviewCord: false
  property real previewX1: 0
  property real previewY1: 0
  property real previewX2: 0
  property real previewY2: 0
  property bool previewValid: true
  property bool previewWillUnplug: false
  property bool animateSignal: true
  property bool panelOpen: false
  property int hoveredCableIndex: -1
  property int selectedCableIndex: -1
  property real pulsePhase: 0.0

  signal cableClicked(var cable)

  readonly property bool hasActiveCable: {
    for (var i = 0; i < cables.length; i++) {
      if (cables[i] && cables[i].active) return true
    }
    return false
  }

  readonly property bool pulseRunning: panelOpen && animateSignal && hasActiveCable && Style.duration(1) > 0

  NumberAnimation on pulsePhase {
    running: root.pulseRunning
    from: 0.0
    to: 1.0
    duration: 2200
    loops: Animation.Infinite
  }

  onPulsePhaseChanged: canvas.requestPaint()
  onCablesChanged: canvas.requestPaint()
  onHasPreviewCordChanged: canvas.requestPaint()
  onPreviewX1Changed: if (hasPreviewCord) canvas.requestPaint()
  onPreviewY1Changed: if (hasPreviewCord) canvas.requestPaint()
  onPreviewX2Changed: if (hasPreviewCord) canvas.requestPaint()
  onPreviewY2Changed: if (hasPreviewCord) canvas.requestPaint()
  onPreviewWillUnplugChanged: if (hasPreviewCord) canvas.requestPaint()
  onHoveredCableIndexChanged: canvas.requestPaint()
  onSelectedCableIndexChanged: canvas.requestPaint()
  onIsLightThemeChanged: canvas.requestPaint()
  onWidthChanged: canvas.requestPaint()
  onHeightChanged: canvas.requestPaint()

  function requestRedraw() {
    canvas.requestPaint()
  }

  function buildGeometries() {
    var out = []
    for (var i = 0; i < cables.length; i++) {
      var c = cables[i]
      if (!c) continue
      var sagBoost = (i % 3) * 7
      var b = Model.cableBezier(c.x1, c.y1, c.x2, c.y2, sagBoost)
      out.push({ cable: c, bezier: b })
    }
    return out
  }

  // Adaptive recessed hardware patch well (warm parchment recess on light themes, deep obsidian on dark)
  Rectangle {
    id: wellBg
    x: root.wellX
    y: 0
    width: Math.max(0, root.wellWidth)
    height: root.height
    radius: Style.space(5)
    color: root.isLightTheme
      ? Util.alpha(Commons.Color.popups.text, 0.055)
      : Util.alpha("#000000", 0.25)
    border.width: Style.space(1)
    border.color: Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.14 : 0.09)
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      ctx.clearRect(0, 0, width, height)

      // 1. Subtle precision dot-matrix grid inside the recessed patch well
      var wx = root.wellX
      var ww = root.wellWidth
      if (ww > 24 && height > 24) {
        ctx.save()
        ctx.fillStyle = String(Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.16 : 0.12))
        var step = Math.max(14, Style.space(16))
        for (var gx = wx + step; gx < wx + ww - 8; gx += step) {
          for (var gy = step; gy < height - 8; gy += step) {
            ctx.beginPath()
            ctx.arc(gx, gy, 0.9, 0, Math.PI * 2)
            ctx.fill()
          }
        }
        // Center datum hairline
        ctx.strokeStyle = String(Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.12 : 0.08))
        ctx.lineWidth = 1
        ctx.beginPath()
        ctx.moveTo(wx + ww / 2, Style.space(8))
        ctx.lineTo(wx + ww / 2, height - Style.space(8))
        ctx.stroke()
        ctx.restore()
      }

      // 2. Draw all patched cables with grounded shadows, plug collars, and directional live signal pulses
      var geoms = root.buildGeometries()
      var shadowRgba = root.isLightTheme ? "rgba(0, 0, 0, 0.16)" : "rgba(0, 0, 0, 0.44)"
      for (var i = 0; i < geoms.length; i++) {
        var g = geoms[i]
        var c = g.cable
        var b = g.bezier
        var isHi = (i === root.hoveredCableIndex || i === root.selectedCableIndex)
        var baseW = isHi ? 3.8 : (c.active ? 2.9 : 2.3)

        ctx.save()
        ctx.lineCap = "round"

        // Grounded drop shadow
        ctx.strokeStyle = shadowRgba
        ctx.lineWidth = baseW + 2.8
        ctx.beginPath()
        ctx.moveTo(b.x1, b.y1 + 3)
        ctx.bezierCurveTo(b.cx1, b.cy1 + 4, b.cx2, b.cy2 + 4, b.x2, b.y2 + 3)
        ctx.stroke()

        // Outer soft halo on hovered/selected cable
        if (isHi) {
          ctx.strokeStyle = String(Util.alpha(c.color, 0.30))
          ctx.lineWidth = baseW + 6.0
          ctx.beginPath()
          ctx.moveTo(b.x1, b.y1)
          ctx.bezierCurveTo(b.cx1, b.cy1, b.cx2, b.cy2, b.x2, b.y2)
          ctx.stroke()
        }

        // Main cable jacket
        ctx.strokeStyle = String(isHi ? c.color : (c.active ? c.color : Util.alpha(c.color, 0.78)))
        ctx.lineWidth = baseW
        ctx.beginPath()
        ctx.moveTo(b.x1, b.y1)
        ctx.bezierCurveTo(b.cx1, b.cy1, b.cx2, b.cy2, b.x2, b.y2)
        ctx.stroke()

        // Specular highlight along upper ridge of cable jacket
        ctx.strokeStyle = root.isLightTheme ? "rgba(255, 255, 255, 0.35)" : "rgba(255, 255, 255, 0.24)"
        ctx.lineWidth = Math.max(0.8, baseW * 0.26)
        ctx.beginPath()
        ctx.moveTo(b.x1, b.y1 - 0.5)
        ctx.bezierCurveTo(b.cx1, b.cy1 - 0.5, b.cx2, b.cy2 - 0.5, b.x2, b.y2 - 0.5)
        ctx.stroke()

        // Machined plug boots centered inside source & destination jack sockets
        ctx.fillStyle = String(c.color)
        ctx.beginPath()
        ctx.arc(b.x1, b.y1, isHi ? 4.8 : 4.0, 0, Math.PI * 2)
        ctx.arc(b.x2, b.y2, isHi ? 4.8 : 4.0, 0, Math.PI * 2)
        ctx.fill()

        // Directional signal comet pulse gliding from Source -> Destination on running streams
        if (c.active && root.pulseRunning) {
          var t = (root.pulsePhase + i * 0.27) % 1.0
          var tTail = Math.max(0.0, t - 0.06)
          var ptHead = Model.evalBezier(b, t)
          var ptMid = Model.evalBezier(b, (t + tTail) * 0.5)
          var ptTail = Model.evalBezier(b, tTail)

          // Soft directional comet tail
          ctx.strokeStyle = String(Util.alpha(c.color, 0.55))
          ctx.lineWidth = baseW + 2.2
          ctx.beginPath()
          ctx.moveTo(ptTail.x, ptTail.y)
          ctx.quadraticCurveTo(ptMid.x, ptMid.y, ptHead.x, ptHead.y)
          ctx.stroke()

          // Glowing pulse head
          ctx.fillStyle = String(Util.alpha(c.color, 0.35))
          ctx.beginPath()
          ctx.arc(ptHead.x, ptHead.y, 5.6, 0, Math.PI * 2)
          ctx.fill()
          ctx.fillStyle = root.isLightTheme ? "#ffffff" : "#ffffff"
          ctx.beginPath()
          ctx.arc(ptHead.x, ptHead.y, 2.3, 0, Math.PI * 2)
          ctx.fill()
        }

        // Hover midpoint disconnect badge
        if (i === root.hoveredCableIndex) {
          var mid = Model.evalBezier(b, 0.5)
          ctx.fillStyle = String(Commons.Color.popups.background)
          ctx.strokeStyle = String(Commons.Color.urgent)
          ctx.lineWidth = 1.6
          ctx.beginPath()
          ctx.arc(mid.x, mid.y, 9.5, 0, Math.PI * 2)
          ctx.fill()
          ctx.stroke()

          ctx.strokeStyle = String(Commons.Color.urgent)
          ctx.lineWidth = 1.6
          ctx.beginPath()
          ctx.moveTo(mid.x - 3.2, mid.y - 3.2)
          ctx.lineTo(mid.x + 3.2, mid.y + 3.2)
          ctx.moveTo(mid.x + 3.2, mid.y - 3.2)
          ctx.lineTo(mid.x - 3.2, mid.y + 3.2)
          ctx.stroke()
        }

        ctx.restore()
      }

      // 3. Live tensioned preview cord during drag or click-to-patch arming
      if (root.hasPreviewCord) {
        var pb = Model.cableBezier(root.previewX1, root.previewY1, root.previewX2, root.previewY2, -6)
        var pColor = !root.previewValid || root.previewWillUnplug ? Commons.Color.urgent : Commons.Color.accent
        ctx.save()
        ctx.lineCap = "round"
        ctx.setLineDash([7, 5])
        ctx.strokeStyle = String(Util.alpha(pColor, 0.92))
        ctx.lineWidth = 2.8
        ctx.beginPath()
        ctx.moveTo(pb.x1, pb.y1)
        ctx.bezierCurveTo(pb.cx1, pb.cy1, pb.cx2, pb.cy2, pb.x2, pb.y2)
        ctx.stroke()
        ctx.setLineDash([])

        // Plug tips
        ctx.fillStyle = String(pColor)
        ctx.beginPath()
        ctx.arc(pb.x1, pb.y1, 4.6, 0, Math.PI * 2)
        ctx.arc(pb.x2, pb.y2, 4.6, 0, Math.PI * 2)
        ctx.fill()

        // Midpoint action pill (+ PATCH or × UNPLUG) with subtle floating shadow
        var pmid = Model.evalBezier(pb, 0.5)
        var badgeText = root.previewWillUnplug ? "× UNPLUG" : "+ PATCH"
        ctx.font = "bold 9px " + Style.font.family
        var tw = ctx.measureText(badgeText).width
        var bw = tw + 16
        var bh = 20
        var bx = pmid.x - bw / 2
        var by = pmid.y - bh / 2
        ctx.fillStyle = root.isLightTheme ? "rgba(0, 0, 0, 0.12)" : "rgba(0, 0, 0, 0.52)"
        ctx.beginPath()
        ctx.roundedRect(bx, by + 2, bw, bh, 4, 4)
        ctx.fill()
        ctx.fillStyle = String(Commons.Color.popups.background)
        ctx.strokeStyle = String(pColor)
        ctx.lineWidth = 1.5
        ctx.beginPath()
        ctx.roundedRect(bx, by, bw, bh, 4, 4)
        ctx.fill()
        ctx.stroke()
        ctx.fillStyle = String(pColor)
        ctx.textAlign = "center"
        ctx.textBaseline = "middle"
        ctx.fillText(badgeText, pmid.x, pmid.y + 0.5)
        ctx.restore()
      }
    }
  }

  // Hover & click hit-testing strictly inside the Patch Well strip
  MouseArea {
    id: wellMouse
    x: root.wellX
    y: 0
    width: Math.max(0, root.wellWidth)
    height: root.height
    hoverEnabled: true
    cursorShape: root.hoveredCableIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

    onPositionChanged: function(mouse) {
      var geoms = root.buildGeometries()
      root.hoveredCableIndex = Model.hitTestCables(wellMouse.x + mouse.x, mouse.y, geoms, 13)
    }

    onExited: root.hoveredCableIndex = -1

    onClicked: function(mouse) {
      var geoms = root.buildGeometries()
      var idx = Model.hitTestCables(wellMouse.x + mouse.x, mouse.y, geoms, 14)
      if (idx >= 0 && idx < root.cables.length) {
        root.cableClicked(root.cables[idx])
      }
    }
  }
}
