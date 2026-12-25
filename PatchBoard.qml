import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PatchModel.js" as Model

// Complete interactive studio rack Patchbay view.
// Reusable inside KeyboardPanel (production) and standalone render harnesses (QA).
Item {
  id: root

  property var sources: []
  property var destinations: []
  property var cables: []
  property var scenes: []
  property bool pipewireReady: true
  property bool previewMode: false
  property bool showHardwareMonitors: false
  property bool animateSignal: true
  property bool panelOpen: true
  property bool busy: false
  property string errorMessage: ""
  property string statusMessage: ""
  property string hoverHint: ""
  property var strings: null

  property alias hoveredCableIndex: patchCanvas.hoveredCableIndex

  // Interactive selection / patching state
  property string focusColumn: "source" // "source" | "dest"
  property int selectedSourceIndex: 0
  property int selectedDestIndex: 0
  property string armedSide: ""         // "" | "source" | "dest"
  property string armedKey: ""
  property bool draggingCable: false
  property real dragPointX: 0
  property real dragPointY: 0
  property bool scenesOpen: false
  property bool textInputFocused: sceneInput.activeFocus

  signal patchRequested(var sourceNode, var destNode)
  signal unpatchRequested(var sourceNode, var destNode)
  signal muteRequested(var node)
  signal volumeRequested(var node, real volume)
  signal createBusRequested(string name)
  signal removeBusRequested(var node)
  signal toggleMonitorsRequested()
  signal refreshRequested()
  signal saveSceneRequested(string name)
  signal applySceneRequested(string name)
  signal deleteSceneRequested(string name)

  // Adaptive light/dark detection from live Omarchy popup surface color
  readonly property bool isLightTheme: {
    var bg = Commons.Color.popups.background
    return (bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114) > 0.52
  }

  readonly property int rowHeight: Style.space(62)
  readonly property int rowSpacing: Style.space(8)
  readonly property int bayWidth: Style.space(230)
  readonly property int wellWidth: Style.space(188)
  readonly property int wellGutter: Style.space(8)
  readonly property int maxVisibleRows: 5
  readonly property bool isEmptyErrorState: (!pipewireReady || errorMessage !== "") && sources.length === 0 && destinations.length === 0
  readonly property int rackContentRows: isEmptyErrorState
    ? 1
    : Math.max(1, Math.min(maxVisibleRows, Math.max(sources.length, destinations.length, 3)))
  readonly property int rackHeight: rackContentRows * rowHeight + Math.max(0, rackContentRows - 1) * rowSpacing

  // Exact symmetric width: leftBay + wellGutter + wellWidth + wellGutter + rightBay
  implicitWidth: bayWidth * 2 + wellWidth + wellGutter * 2
  implicitHeight: headerBar.height
    + (scenesDrawer.visible ? scenesDrawer.implicitHeight + Style.space(6) : 0)
    + (armedBanner.visible ? armedBanner.height + Style.space(6) : 0)
    + (errorBanner.visible ? errorBanner.height + Style.space(6) : 0)
    + colHeader.height
    + rackHeight
    + (quietHint.visible ? quietHint.height + Style.space(6) : 0)
    + footerBar.height
    + Style.space(22)

  function t(key, fallback) {
    if (strings && typeof strings.t === "function") {
      var v = strings.t(key)
      if (v && v !== key) return v
    }
    return fallback
  }

  function tn(key, count, fallbackOne, fallbackOther) {
    if (strings && typeof strings.tn === "function") {
      var v = strings.tn(key, count)
      if (v && v !== key) return v.arg(Commons.I18n.formatNumber(count))
    }
    return (count === 1 ? fallbackOne : fallbackOther).replace("%1", String(count))
  }

  function findSourceByKey(key) {
    for (var i = 0; i < sources.length; i++) if (sources[i].key === key) return sources[i]
    return null
  }

  function findDestByKey(key) {
    for (var i = 0; i < destinations.length; i++) if (destinations[i].key === key) return destinations[i]
    return null
  }

  function cablePalette(index) {
    // High-contrast theme-anchored studio cable palette adapted for both light & dark themes
    var darkPalette = [
      Commons.Color.accent,
      Commons.Color.warning,
      Commons.Color.popups.text,
      Commons.Color.urgent,
      Qt.tint(Commons.Color.accent, Util.alpha(Commons.Color.warning, 0.45))
    ]
    var lightPalette = [
      Commons.Color.accent,
      Commons.Color.warning,
      Commons.Color.popups.text,
      Commons.Color.urgent,
      Qt.darker(Commons.Color.accent, 1.35)
    ]
    var pal = isLightTheme ? lightPalette : darkPalette
    return pal[Math.abs(index) % pal.length]
  }

  function sourcePlugColor(key) {
    for (var i = 0; i < cables.length; i++) {
      if (cables[i].sourceKey === key) return cablePalette(i)
    }
    return Commons.Color.accent
  }

  function destPlugColor(key) {
    for (var i = 0; i < cables.length; i++) {
      if (cables[i].destKey === key) return cablePalette(i)
    }
    return Commons.Color.accent
  }

  function isPlugged(key, side) {
    return cableCountFor(key, side) > 0
  }

  function cableCountFor(key, side) {
    var count = 0
    for (var i = 0; i < cables.length; i++) {
      if (side === "source" && cables[i].sourceKey === key) count++
      if (side === "dest" && cables[i].destKey === key) count++
    }
    return count
  }

  // Pixel-exact jack socket center coordinates in rackArea space (works with any width & RTL)
  function jackCoordInRack(side, index) {
    var mirror = LayoutMirroring.enabled
    var isLeftSide = (side === "source") ? !mirror : mirror
    var rw = rackArea.width > 0 ? rackArea.width : root.implicitWidth
    var inset = Style.space(17)
    var x = isLeftSide ? (root.bayWidth - inset) : (rw - root.bayWidth + inset)
    var scrollY = (side === "source") ? sourceFlick.contentY : destFlick.contentY
    var y = index * (root.rowHeight + root.rowSpacing) + root.rowHeight / 2 - scrollY
    return { x: x, y: y }
  }

  function buildCanvasCables() {
    var srcIndex = {}
    var dstIndex = {}
    for (var i = 0; i < sources.length; i++) srcIndex[sources[i].key] = i
    for (var j = 0; j < destinations.length; j++) dstIndex[destinations[j].key] = j

    var list = []
    for (var k = 0; k < cables.length; k++) {
      var c = cables[k]
      var si = srcIndex[c.sourceKey]
      var di = dstIndex[c.destKey]
      if (si === undefined || di === undefined) continue
      var p1 = jackCoordInRack("source", si)
      var p2 = jackCoordInRack("dest", di)
      list.push({
        id: c.id,
        sourceKey: c.sourceKey,
        destKey: c.destKey,
        sourceLabel: c.sourceLabel,
        destLabel: c.destLabel,
        active: !!c.active,
        channelCount: c.channelCount || 2,
        x1: p1.x,
        y1: p1.y,
        x2: p2.x,
        y2: p2.y,
        color: cablePalette(k)
      })
    }
    return list
  }

  function clearArm() {
    armedSide = ""
    armedKey = ""
    draggingCable = false
  }

  function togglePatchBetween(sNode, dNode) {
    if (!Model.canPatch(sNode, dNode)) return
    if (Model.findCable(cables, sNode.key, dNode.key)) {
      unpatchRequested(sNode, dNode)
    } else {
      patchRequested(sNode, dNode)
    }
  }

  function handleJackClick(node, side) {
    if (!node) return
    if (armedSide === "" || armedSide === side) {
      if (armedKey === node.key) {
        clearArm()
      } else {
        armedSide = side
        armedKey = node.key
      }
      return
    }
    var sNode = side === "source" ? node : findSourceByKey(armedKey)
    var dNode = side === "dest" ? node : findDestByKey(armedKey)
    clearArm()
    togglePatchBetween(sNode, dNode)
  }

  function handleDragStart(node, side, sceneX, sceneY) {
    if (!node) return
    armedSide = side
    armedKey = node.key
    draggingCable = true
    var pt = rackArea.mapFromItem(null, sceneX, sceneY)
    dragPointX = pt.x
    dragPointY = pt.y
  }

  function handleDragMove(sceneX, sceneY) {
    if (!draggingCable) return
    var pt = rackArea.mapFromItem(null, sceneX, sceneY)
    dragPointX = pt.x
    dragPointY = pt.y
  }

  function handleDragRelease(sceneX, sceneY) {
    if (!draggingCable) return
    var pt = rackArea.mapFromItem(null, sceneX, sceneY)
    var targetSide = (armedSide === "source") ? "dest" : "source"
    var targetList = (targetSide === "source") ? sources : destinations
    var hitIndex = -1
    var mirror = LayoutMirroring.enabled
    var targetOnLeft = (targetSide === "source") ? !mirror : mirror
    var rw = rackArea.width > 0 ? rackArea.width : root.implicitWidth
    var inX = targetOnLeft ? (pt.x <= root.bayWidth + Style.space(24)) : (pt.x >= rw - root.bayWidth - Style.space(24))
    if (inX) {
      var scrollY = (targetSide === "source") ? sourceFlick.contentY : destFlick.contentY
      var idx = Math.floor((pt.y + scrollY) / (root.rowHeight + root.rowSpacing))
      if (idx >= 0 && idx < targetList.length) hitIndex = idx
    }
    if (hitIndex >= 0) {
      var targetNode = targetList[hitIndex]
      var sNode = armedSide === "source" ? findSourceByKey(armedKey) : targetNode
      var dNode = armedSide === "dest" ? findDestByKey(armedKey) : targetNode
      clearArm()
      togglePatchBetween(sNode, dNode)
    } else {
      clearArm()
    }
  }

  function moveCursor(dx, dy) {
    if (dx !== 0) {
      focusColumn = (focusColumn === "source") ? "dest" : "source"
    }
    if (dy !== 0) {
      if (focusColumn === "source" && sources.length > 0) {
        selectedSourceIndex = Math.max(0, Math.min(sources.length - 1, selectedSourceIndex + dy))
      } else if (focusColumn === "dest" && destinations.length > 0) {
        selectedDestIndex = Math.max(0, Math.min(destinations.length - 1, selectedDestIndex + dy))
      }
    }
  }

  function activateFocused() {
    if (focusColumn === "source" && selectedSourceIndex >= 0 && selectedSourceIndex < sources.length) {
      var sn = sources[selectedSourceIndex]
      handleJackClick(sn, "source")
      if (armedSide === "source" && destinations.length > 0) focusColumn = "dest"
    } else if (focusColumn === "dest" && selectedDestIndex >= 0 && selectedDestIndex < destinations.length) {
      var dn = destinations[selectedDestIndex]
      handleJackClick(dn, "dest")
      if (armedSide === "dest" && sources.length > 0) focusColumn = "source"
    }
  }

  function muteFocused() {
    var node = focusColumn === "source" ? sources[selectedSourceIndex] : destinations[selectedDestIndex]
    if (node) muteRequested(node)
  }

  function stepVolumeFocused(delta) {
    var node = focusColumn === "source" ? sources[selectedSourceIndex] : destinations[selectedDestIndex]
    if (!node || !node.nodeId) return
    var cur = isFinite(Number(node.volume)) ? Number(node.volume) : 1.0
    volumeRequested(node, Model.clampVolume(cur + delta))
  }

  function unplugFocused() {
    var node = focusColumn === "source" ? sources[selectedSourceIndex] : destinations[selectedDestIndex]
    if (!node) return
    for (var i = 0; i < cables.length; i++) {
      var c = cables[i]
      if ((focusColumn === "source" && c.sourceKey === node.key) || (focusColumn === "dest" && c.destKey === node.key)) {
        var sn = findSourceByKey(c.sourceKey)
        var dn = findDestByKey(c.destKey)
        if (sn && dn) unpatchRequested(sn, dn)
        return
      }
    }
  }

  onSourcesChanged: {
    if (selectedSourceIndex >= sources.length) selectedSourceIndex = Math.max(0, sources.length - 1)
    patchCanvas.cables = buildCanvasCables()
  }
  onDestinationsChanged: {
    if (selectedDestIndex >= destinations.length) selectedDestIndex = Math.max(0, destinations.length - 1)
    patchCanvas.cables = buildCanvasCables()
  }
  onCablesChanged: patchCanvas.cables = buildCanvasCables()
  onIsLightThemeChanged: patchCanvas.cables = buildCanvasCables()
  onWidthChanged: patchCanvas.cables = buildCanvasCables()

  // Live preview cord geometry + plug/unplug state
  readonly property var previewState: {
    if (armedSide === "" || armedKey === "") return null
    var list = armedSide === "source" ? sources : destinations
    var idx = -1
    for (var i = 0; i < list.length; i++) {
      if (list[i].key === armedKey) { idx = i; break }
    }
    if (idx < 0) return null
    var startPt = jackCoordInRack(armedSide, idx)
    var endPt = null
    var willUnplug = false
    var valid = true
    if (draggingCable) {
      endPt = { x: dragPointX, y: dragPointY }
    } else if (armedSide === "source" && destinations.length > 0) {
      var di = Math.min(selectedDestIndex, destinations.length - 1)
      endPt = jackCoordInRack("dest", di)
      valid = Model.canPatch(list[idx], destinations[di])
      willUnplug = !!Model.findCable(cables, list[idx].key, destinations[di].key)
    } else if (armedSide === "dest" && sources.length > 0) {
      var si = Math.min(selectedSourceIndex, sources.length - 1)
      endPt = jackCoordInRack("source", si)
      valid = Model.canPatch(sources[si], list[idx])
      willUnplug = !!Model.findCable(cables, sources[si].key, list[idx].key)
    }
    if (!endPt) return null
    return { x1: startPt.x, y1: startPt.y, x2: endPt.x, y2: endPt.y, valid: valid, willUnplug: willUnplug }
  }

  Column {
    id: mainCol
    anchors.fill: parent
    spacing: Style.space(6)

    // 1. Studio Rack Header Bar
    Item {
      id: headerBar
      width: parent.width
      height: Style.space(34)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        PlainText {
          text: "󱡬"
          color: Commons.Color.accent
          font.pixelSize: Style.font.heading
          anchors.verticalCenter: parent.verticalCenter
        }

        PlainText {
          text: root.t("title", "PATCHBAY")
          font.pixelSize: Style.font.subtitle
          font.bold: true
          font.letterSpacing: 1.3
          anchors.verticalCenter: parent.verticalCenter
        }

        // Active patch counter pill
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(20)
          width: patchCountLabel.implicitWidth + Style.space(14)
          radius: Style.space(3)
          color: root.cables.length > 0
            ? Util.alpha(Commons.Color.accent, 0.16)
            : Util.alpha(Commons.Color.popups.text, 0.06)
          border.width: Style.space(1)
          border.color: root.cables.length > 0
            ? Util.alpha(Commons.Color.accent, 0.45)
            : Util.alpha(Commons.Color.popups.text, 0.16)

          PlainText {
            id: patchCountLabel
            anchors.centerIn: parent
            text: root.tn("badge.patches", root.cables.length, "%1 PATCH", "%1 PATCHES")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: root.cables.length > 0 ? Commons.Color.accent : Commons.Color.muted
          }
        }

        // Clearly labeled PREVIEW pill only when previewMode is active
        Rectangle {
          visible: root.previewMode
          anchors.verticalCenter: parent.verticalCenter
          height: Style.space(20)
          width: prevLabel.implicitWidth + Style.space(12)
          radius: Style.space(3)
          color: Util.alpha(Commons.Color.warning, 0.16)
          border.width: Style.space(1)
          border.color: Util.alpha(Commons.Color.warning, 0.55)

          PlainText {
            id: prevLabel
            anchors.centerIn: parent
            text: root.t("badge.preview", "PREVIEW")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: Commons.Color.warning
          }
        }
      }

      // Header hardware action buttons
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)

        Rectangle {
          height: Style.space(24)
          width: newBusTxt.implicitWidth + Style.space(16)
          radius: Style.space(3)
          color: newBusMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.20) : Util.alpha(Commons.Color.popups.text, 0.06)
          border.width: Style.space(1)
          border.color: newBusMouse.containsMouse ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.20)

          PlainText {
            id: newBusTxt
            anchors.centerIn: parent
            text: root.t("btn.newBus", "+ BUS")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: newBusMouse.containsMouse ? Commons.Color.accent : Commons.Color.popups.text
          }
          MouseArea {
            id: newBusMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.hoverHint = "Spawn a virtual PipeWire stereo bus (V)"
            onExited: root.hoverHint = ""
            onClicked: root.createBusRequested("")
          }
        }

        Rectangle {
          height: Style.space(24)
          width: monTxt.implicitWidth + Style.space(14)
          radius: Style.space(3)
          color: root.showHardwareMonitors ? Util.alpha(Commons.Color.accent, 0.18) : (monMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.10) : Util.alpha(Commons.Color.popups.text, 0.06))
          border.width: Style.space(1)
          border.color: root.showHardwareMonitors ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.20)

          PlainText {
            id: monTxt
            anchors.centerIn: parent
            text: root.t("btn.monitors", "MON")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: root.showHardwareMonitors ? Commons.Color.accent : Commons.Color.popups.text
          }
          MouseArea {
            id: monMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.hoverHint = "Show hardware output monitor feeds in Sources"
            onExited: root.hoverHint = ""
            onClicked: root.toggleMonitorsRequested()
          }
        }

        Rectangle {
          height: Style.space(24)
          width: scenesTxt.implicitWidth + Style.space(16)
          radius: Style.space(3)
          color: root.scenesOpen ? Util.alpha(Commons.Color.accent, 0.18) : (scenesMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.10) : Util.alpha(Commons.Color.popups.text, 0.06))
          border.width: Style.space(1)
          border.color: root.scenesOpen ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.20)

          PlainText {
            id: scenesTxt
            anchors.centerIn: parent
            text: root.t("btn.scenes", "SCENES")
            font.pixelSize: Style.font.caption
            font.bold: true
            color: root.scenesOpen ? Commons.Color.accent : Commons.Color.popups.text
          }
          MouseArea {
            id: scenesMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.hoverHint = "Save and recall PipeWire cable snapshots (S)"
            onExited: root.hoverHint = ""
            onClicked: root.scenesOpen = !root.scenesOpen
          }
        }

        Rectangle {
          height: Style.space(24)
          width: Style.space(26)
          radius: Style.space(3)
          color: refMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.12) : Util.alpha(Commons.Color.popups.text, 0.06)
          border.width: Style.space(1)
          border.color: Util.alpha(Commons.Color.popups.text, 0.20)

          PlainText {
            anchors.centerIn: parent
            text: "󰑐"
            font.pixelSize: Style.font.bodySmall
            color: root.busy ? Commons.Color.accent : Commons.Color.popups.text
          }
          MouseArea {
            id: refMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.hoverHint = "Refresh PipeWire graph (R)"
            onExited: root.hoverHint = ""
            onClicked: root.refreshRequested()
          }
        }
      }

      Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(1)
        color: Util.alpha(Commons.Color.popups.text, 0.14)
      }
    }

    // 2. Collapsible Scenes Drawer
    Rectangle {
      id: scenesDrawer
      visible: root.scenesOpen
      width: parent.width
      implicitHeight: scenesCol.implicitHeight + Style.space(16)
      height: implicitHeight
      radius: Style.space(4)
      color: Util.alpha(Commons.Color.popups.text, 0.04)
      border.width: Style.space(1)
      border.color: Util.alpha(Commons.Color.popups.text, 0.14)

      Column {
        id: scenesCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(8)
        spacing: Style.space(8)

        Row {
          width: parent.width
          spacing: Style.space(6)

          Rectangle {
            width: parent.width - saveBtn.width - Style.space(6)
            height: Style.space(26)
            radius: Style.space(3)
            color: Commons.Color.popups.background
            border.width: Style.space(1)
            border.color: sceneInput.activeFocus ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.22)

            TextInput {
              id: sceneInput
              anchors.fill: parent
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)
              verticalAlignment: TextInput.AlignVCenter
              color: Commons.Color.popups.text
              selectionColor: Util.alpha(Commons.Color.accent, 0.35)
              selectedTextColor: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              maximumLength: 40
              clip: true
              onAccepted: {
                var clean = Model.validateSceneName(text)
                if (clean.length > 0) {
                  root.saveSceneRequested(clean)
                  text = ""
                }
              }

              PlainText {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: sceneInput.text.length === 0
                text: root.t("scene.placeholder", "Scene name (e.g. Call + Music)")
                font.pixelSize: Style.font.bodySmall
                color: Commons.Color.muted
              }
            }
          }

          Rectangle {
            id: saveBtn
            height: Style.space(26)
            width: saveLbl.implicitWidth + Style.space(16)
            radius: Style.space(3)
            color: saveMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.24) : Util.alpha(Commons.Color.accent, 0.14)
            border.width: Style.space(1)
            border.color: Commons.Color.accent

            PlainText {
              id: saveLbl
              anchors.centerIn: parent
              text: root.t("btn.saveScene", "SAVE CURRENT")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: Commons.Color.accent
            }
            MouseArea {
              id: saveMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var clean = Model.validateSceneName(sceneInput.text || ("Scene " + (root.scenes.length + 1)))
                if (clean.length > 0) {
                  root.saveSceneRequested(clean)
                  sceneInput.text = ""
                }
              }
            }
          }
        }

        PlainText {
          visible: root.scenes.length === 0
          width: parent.width
          text: root.t("scene.empty", "No saved patch scenes yet. Wire your cables and save a snapshot.")
          font.pixelSize: Style.font.caption
          color: Commons.Color.muted
        }

        Flow {
          visible: root.scenes.length > 0
          width: parent.width
          spacing: Style.space(6)

          Repeater {
            model: root.scenes
            Rectangle {
              required property var modelData
              height: Style.space(26)
              width: scRow.implicitWidth + Style.space(14)
              radius: Style.space(3)
              color: scMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.16) : Util.alpha(Commons.Color.popups.text, 0.06)
              border.width: Style.space(1)
              border.color: scMouse.containsMouse ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.18)

              Row {
                id: scRow
                anchors.centerIn: parent
                spacing: Style.space(6)

                PlainText {
                  text: "󰃀"
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.accent
                  anchors.verticalCenter: parent.verticalCenter
                }
                PlainText {
                  text: Model.sanitizeText(modelData.name, 26)
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  anchors.verticalCenter: parent.verticalCenter
                }
                PlainText {
                  text: "(" + (modelData.cables ? modelData.cables.length : 0) + ")"
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.muted
                  anchors.verticalCenter: parent.verticalCenter
                }
                PlainText {
                  text: "󰅖"
                  font.pixelSize: Style.font.caption
                  color: scDelMouse.containsMouse ? Commons.Color.urgent : Commons.Color.muted
                  anchors.verticalCenter: parent.verticalCenter
                  MouseArea {
                    id: scDelMouse
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.deleteSceneRequested(modelData.name)
                  }
                }
              }

              MouseArea {
                id: scMouse
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.rightMargin: Style.space(20)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.applySceneRequested(modelData.name)
              }
            }
          }
        }
      }
    }

    // 3. Armed patching banner
    Rectangle {
      id: armedBanner
      visible: root.armedKey !== ""
      width: parent.width
      height: Style.space(24)
      radius: Style.space(3)
      color: Util.alpha(Commons.Color.accent, 0.14)
      border.width: Style.space(1)
      border.color: Util.alpha(Commons.Color.accent, 0.5)

      PlainText {
        anchors.centerIn: parent
        width: parent.width - Style.space(16)
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Style.font.caption
        font.bold: true
        color: Commons.Color.accent
        text: {
          var node = root.armedSide === "source" ? root.findSourceByKey(root.armedKey) : root.findDestByKey(root.armedKey)
          var nm = node ? Model.sanitizeText(node.label, 28).toUpperCase() : ""
          return root.t("armed.banner", "PATCHING FROM %1  —  CLICK ANY DESTINATION JACK OR PRESS ESC").replace("%1", nm)
        }
      }
    }

    // 4. Error banner with inline Retry button
    Rectangle {
      id: errorBanner
      visible: !root.pipewireReady || root.errorMessage !== ""
      width: parent.width
      height: Style.space(30)
      radius: Style.space(3)
      color: Util.alpha(Commons.Color.urgent, 0.14)
      border.width: Style.space(1)
      border.color: Commons.Color.urgent

      PlainText {
        anchors.left: parent.left
        anchors.leftMargin: Style.space(10)
        anchors.right: retryBtn.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        font.pixelSize: Style.font.caption
        color: Commons.Color.urgent
        text: root.errorMessage !== "" ? Model.sanitizeText(root.errorMessage, 96) : root.t("error.pipewire", "Could not reach PipeWire.")
      }

      Rectangle {
        id: retryBtn
        anchors.right: parent.right
        anchors.rightMargin: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(20)
        width: retryTxt.implicitWidth + Style.space(12)
        radius: Style.space(3)
        color: retryMouse.containsMouse ? Util.alpha(Commons.Color.urgent, 0.28) : Util.alpha(Commons.Color.urgent, 0.16)
        border.width: Style.space(1)
        border.color: Commons.Color.urgent

        PlainText {
          id: retryTxt
          anchors.centerIn: parent
          text: "RETRY"
          font.pixelSize: Style.font.caption
          font.bold: true
          color: Commons.Color.urgent
        }
        MouseArea {
          id: retryMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.refreshRequested()
        }
      }
    }

    // 5. Bay Column Headers (with scrollable count badges when >5 nodes)
    Item {
      id: colHeader
      width: parent.width
      height: Style.space(18)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)
        PlainText {
          text: root.t("col.sources", "SOURCES  ·  OUT")
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.0
          color: root.focusColumn === "source" ? Commons.Color.popups.text : Commons.Color.muted
        }
        PlainText {
          visible: root.sources.length > root.maxVisibleRows
          text: "(" + root.sources.length + " · scroll)"
          font.pixelSize: Style.font.caption
          color: Commons.Color.accent
        }
      }

      PlainText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        text: root.t("col.well", "PATCH WELL")
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.2
        color: Commons.Color.muted
      }

      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)
        PlainText {
          visible: root.destinations.length > root.maxVisibleRows
          text: "(" + root.destinations.length + " · scroll)"
          font.pixelSize: Style.font.caption
          color: Commons.Color.accent
        }
        PlainText {
          text: root.t("col.destinations", "IN  ·  DESTINATIONS")
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.0
          color: root.focusColumn === "dest" ? Commons.Color.popups.text : Commons.Color.muted
        }
      }
    }

    // 6. Three-Column Studio Patchbay Rack
    Item {
      id: rackArea
      width: parent.width
      height: root.rackHeight
      clip: true
      onWidthChanged: patchCanvas.cables = root.buildCanvasCables()

      // Left Bay: Sources
      Flickable {
        id: sourceFlick
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.bayWidth
        contentWidth: width
        contentHeight: sourceCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentYChanged: patchCanvas.cables = root.buildCanvasCables()

        Column {
          id: sourceCol
          width: parent.width
          spacing: root.rowSpacing

          Repeater {
            model: root.sources
            PatchJackRow {
              required property var modelData
              required property int index
              width: sourceCol.width
              nodeData: modelData
              side: "source"
              isLightTheme: root.isLightTheme
              strings: root.strings
              selected: root.focusColumn === "source" && root.selectedSourceIndex === index
              armed: root.armedSide === "source" && root.armedKey === modelData.key
              compatibleTarget: root.armedSide === "dest" && Model.canPatch(modelData, root.findDestByKey(root.armedKey))
              plugged: root.isPlugged(modelData.key, "source")
              cableCount: root.cableCountFor(modelData.key, "source")
              plugColor: root.sourcePlugColor(modelData.key)
              onRowFocused: { root.focusColumn = "source"; root.selectedSourceIndex = index }
              onJackClicked: function(n, s) { root.handleJackClick(n, s) }
              onJackDragStarted: function(n, s, sx, sy) { root.handleDragStart(n, s, sx, sy) }
              onJackDragMoved: function(sx, sy) { root.handleDragMove(sx, sy) }
              onJackDragReleased: function(sx, sy) { root.handleDragRelease(sx, sy) }
              onMuteToggled: function(n) { root.muteRequested(n) }
              onVolumeChanged: function(n, v) { root.volumeRequested(n, v) }
            }
          }

          Rectangle {
            visible: root.sources.length === 0
            width: sourceCol.width
            height: root.rowHeight
            radius: Style.space(4)
            color: Util.alpha(Commons.Color.popups.text, 0.03)
            border.width: Style.space(1)
            border.color: Util.alpha(Commons.Color.popups.text, 0.1)
            PlainText {
              anchors.centerIn: parent
              text: root.t("empty.sources", "No active audio sources")
              font.pixelSize: Style.font.caption
              color: Commons.Color.muted
            }
          }
        }
      }

      // Subtle left bay scroll thumb placed cleanly inside the inner gutter (zero card border overlap)
      Rectangle {
        visible: sourceFlick.contentHeight > sourceFlick.height + 2
        x: root.bayWidth + Style.space(2)
        y: sourceFlick.visibleArea.yPosition * sourceFlick.height
        width: Style.space(3)
        height: Math.max(Style.space(24), sourceFlick.visibleArea.heightRatio * sourceFlick.height)
        radius: width / 2
        color: Util.alpha(Commons.Color.accent, 0.65)
      }

      // Right Bay: Destinations
      Flickable {
        id: destFlick
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.bayWidth
        contentWidth: width
        contentHeight: destCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentYChanged: patchCanvas.cables = root.buildCanvasCables()

        Column {
          id: destCol
          width: parent.width
          spacing: root.rowSpacing

          Repeater {
            model: root.destinations
            PatchJackRow {
              required property var modelData
              required property int index
              width: destCol.width
              nodeData: modelData
              side: "dest"
              isLightTheme: root.isLightTheme
              strings: root.strings
              selected: root.focusColumn === "dest" && root.selectedDestIndex === index
              armed: root.armedSide === "dest" && root.armedKey === modelData.key
              compatibleTarget: root.armedSide === "source" && Model.canPatch(root.findSourceByKey(root.armedKey), modelData)
              plugged: root.isPlugged(modelData.key, "dest")
              cableCount: root.cableCountFor(modelData.key, "dest")
              plugColor: root.destPlugColor(modelData.key)
              onRowFocused: { root.focusColumn = "dest"; root.selectedDestIndex = index }
              onJackClicked: function(n, s) { root.handleJackClick(n, s) }
              onJackDragStarted: function(n, s, sx, sy) { root.handleDragStart(n, s, sx, sy) }
              onJackDragMoved: function(sx, sy) { root.handleDragMove(sx, sy) }
              onJackDragReleased: function(sx, sy) { root.handleDragRelease(sx, sy) }
              onMuteToggled: function(n) { root.muteRequested(n) }
              onVolumeChanged: function(n, v) { root.volumeRequested(n, v) }
              onRemoveBusRequested: function(n) { root.removeBusRequested(n) }
            }
          }

          Rectangle {
            visible: root.destinations.length === 0
            width: destCol.width
            height: root.rowHeight
            radius: Style.space(4)
            color: Util.alpha(Commons.Color.popups.text, 0.03)
            border.width: Style.space(1)
            border.color: Util.alpha(Commons.Color.popups.text, 0.1)
            PlainText {
              anchors.centerIn: parent
              text: root.t("empty.destinations", "No audio destinations")
              font.pixelSize: Style.font.caption
              color: Commons.Color.muted
            }
          }
        }
      }

      // Subtle right bay scroll thumb placed cleanly inside the inner gutter (zero card border overlap)
      Rectangle {
        visible: destFlick.contentHeight > destFlick.height + 2
        x: rackArea.width - root.bayWidth - Style.space(5)
        y: destFlick.visibleArea.yPosition * destFlick.height
        width: Style.space(3)
        height: Math.max(Style.space(24), destFlick.visibleArea.heightRatio * destFlick.height)
        radius: width / 2
        color: Util.alpha(Commons.Color.accent, 0.65)
      }

      // Center Recessed Patch Well + Draped Cables Overlay (flush symmetric gutters!)
      PatchCanvas {
        id: patchCanvas
        anchors.fill: parent
        isLightTheme: root.isLightTheme
        wellX: root.bayWidth + root.wellGutter
        wellWidth: Math.max(Style.space(40), rackArea.width - root.bayWidth * 2 - root.wellGutter * 2)
        cables: root.buildCanvasCables()
        animateSignal: root.animateSignal
        panelOpen: root.panelOpen
        hasPreviewCord: root.previewState !== null
        previewX1: root.previewState ? root.previewState.x1 : 0
        previewY1: root.previewState ? root.previewState.y1 : 0
        previewX2: root.previewState ? root.previewState.x2 : 0
        previewY2: root.previewState ? root.previewState.y2 : 0
        previewValid: root.previewState ? root.previewState.valid : true
        previewWillUnplug: root.previewState ? root.previewState.willUnplug : false
        onCableClicked: function(c) {
          var sn = root.findSourceByKey(c.sourceKey)
          var dn = root.findDestByKey(c.destKey)
          if (sn && dn) root.unpatchRequested(sn, dn)
        }
      }
    }

    // 7. Quiet Desk Helper Hint
    Rectangle {
      id: quietHint
      visible: root.pipewireReady && root.errorMessage === "" && root.cables.length === 0
      width: parent.width
      height: Style.space(26)
      radius: Style.space(3)
      color: Util.alpha(Commons.Color.popups.text, 0.04)
      border.width: Style.space(1)
      border.color: Util.alpha(Commons.Color.popups.text, 0.11)

      PlainText {
        anchors.centerIn: parent
        width: parent.width - Style.space(16)
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Style.font.caption
        color: Commons.Color.muted
        text: root.t("empty.hint", "Quiet desk — drag Mic to Headphones to monitor, or click + BUS to create a virtual studio bus.")
      }
    }

    // 8. Footer: Cleanly swaps between keyboard hints, contextual hover help, and full-width action status
    Item {
      id: footerBar
      width: parent.width
      height: Style.space(24)

      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(1)
        color: Util.alpha(Commons.Color.popups.text, 0.12)
      }

      PlainText {
        visible: root.statusMessage === ""
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Style.space(2)
        text: root.hoverHint !== ""
          ? root.hoverHint
          : root.t("footer.hints", "Drag jack or Space to patch  ·  M mute  ·  V new bus  ·  S scenes  ·  X unplug")
        font.pixelSize: Style.font.caption
        color: root.hoverHint !== "" ? Commons.Color.popups.text : Commons.Color.muted
      }

      Row {
        visible: root.statusMessage !== ""
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Style.space(2)
        spacing: Style.space(6)

        PlainText {
          text: "󰄬"
          font.pixelSize: Style.font.caption
          font.bold: true
          color: Commons.Color.accent
          anchors.verticalCenter: parent.verticalCenter
        }
        PlainText {
          width: parent.width - Style.space(18)
          text: Model.sanitizeText(root.statusMessage, 72)
          font.pixelSize: Style.font.caption
          font.bold: true
          color: Commons.Color.accent
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }
}
