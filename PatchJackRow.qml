import QtQuick
import qs.Commons
import qs.Commons as Commons
import "PatchModel.js" as Model

// Single hardware-inspired source or destination bay card with an integrated
// 3.5mm jack socket, mute toggle, live volume rail, and optional virtual-bus remove button.
Item {
  id: root

  required property var nodeData
  required property string side // "source" | "dest"
  property bool selected: false
  property bool armed: false
  property bool compatibleTarget: false
  property bool plugged: false
  property int cableCount: 0
  property color plugColor: Commons.Color.accent
  property bool isLightTheme: false
  property var strings: null

  signal jackClicked(var node, string side)
  signal jackDragStarted(var node, string side, real sceneX, real sceneY)
  signal jackDragMoved(real sceneX, real sceneY)
  signal jackDragReleased(real sceneX, real sceneY)
  signal muteToggled(var node)
  signal volumeChanged(var node, real newVolume)
  signal removeBusRequested(var node)
  signal rowFocused(var node, string side)

  readonly property bool isSource: side === "source"
  readonly property bool isRunning: nodeData && nodeData.state === "running"
  readonly property bool isMuted: !!(nodeData && nodeData.muted)
  readonly property bool isBus: !!(nodeData && nodeData.isBus)
  readonly property real volumeVal: nodeData && isFinite(Number(nodeData.volume)) ? Number(nodeData.volume) : 1.0
  readonly property real jackCenterInset: Style.space(17)

  height: Style.space(62)

  function t(key, fallback) {
    if (strings && typeof strings.t === "function") {
      var v = strings.t(key)
      if (v && v !== key) return v
    }
    return fallback
  }

  function tagLine() {
    if (!nodeData) return ""
    var parts = [Model.formatChannels(nodeData.channels)]
    if (isMuted) {
      parts.push(t("state.muted", "MUTED"))
    } else if (isRunning) {
      parts.push(t("state.live", "LIVE"))
    } else if (isBus) {
      parts.push(t("state.bus", "BUS"))
    } else if (nodeData.isDefault) {
      parts.push(t("state.default", "DEFAULT"))
    } else if (nodeData.role === "monitor") {
      parts.push(t("state.monitor", "MON"))
    } else if (nodeData.role === "app-out" || nodeData.role === "app-in") {
      parts.push(t("state.app", "APP"))
    } else {
      parts.push(t("state.hw", "HW"))
    }
    if (nodeData.subtitle && String(nodeData.subtitle).length > 0) {
      parts.push(Model.sanitizeText(nodeData.subtitle, 16))
    }
    return parts.join(" · ")
  }

  Rectangle {
    id: frame
    anchors.fill: parent
    radius: Math.max(Style.space(4), Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(8)) : Style.space(4))
    color: root.armed
      ? Util.alpha(Commons.Color.accent, root.isLightTheme ? 0.14 : 0.16)
      : (root.selected || cardHover.hovered
        ? Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.065 : 0.08)
        : Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.03 : 0.035))
    border.width: Style.space(1)
    border.color: root.armed
      ? Commons.Color.accent
      : (root.compatibleTarget
        ? Util.alpha(Commons.Color.accent, 0.78)
        : (root.selected
          ? Util.alpha(Commons.Color.popups.text, 0.45)
          : Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.16 : 0.13)))

    Behavior on color {
      ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }
    Behavior on border.color {
      ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }

    HoverHandler { id: cardHover }

    // Scroll wheel anywhere on the card adjusts this node's PipeWire volume smoothly
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) {
        if (!root.nodeData || !root.nodeData.nodeId) return
        var step = event.angleDelta.y > 0 ? 0.05 : -0.05
        var next = Model.clampVolume(root.volumeVal + step)
        root.volumeChanged(root.nodeData, next)
        event.accepted = true
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) {
        root.rowFocused(root.nodeData, root.side)
        if (mouse.button === Qt.RightButton) {
          root.muteToggled(root.nodeData)
        } else if (root.compatibleTarget) {
          root.jackClicked(root.nodeData, root.side)
        }
      }
    }

    // Content column
    Item {
      id: contentBox
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.left: root.isSource ? parent.left : jackWell.right
      anchors.right: root.isSource ? jackWell.left : parent.right
      anchors.leftMargin: root.isSource ? Style.space(10) : Style.space(4)
      anchors.rightMargin: root.isSource ? Style.space(4) : Style.space(10)
      anchors.topMargin: Style.space(7)
      anchors.bottomMargin: Style.space(7)

      // Top row: mute icon + title + optional remove bus button
      Row {
        id: titleRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Style.space(6)

        Rectangle {
          id: iconBtn
          width: Style.space(20)
          height: Style.space(20)
          radius: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          color: iconMouse.containsMouse
            ? Util.alpha(Commons.Color.popups.text, 0.12)
            : "transparent"

          PlainText {
            anchors.centerIn: parent
            text: Model.nodeIcon(root.nodeData)
            font.pixelSize: Style.font.body
            color: root.isMuted
              ? Commons.Color.urgent
              : (root.isRunning || root.plugged ? root.plugColor : Commons.Color.muted)
          }

          MouseArea {
            id: iconMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.muteToggled(root.nodeData)
          }
        }

        PlainText {
          id: titleLabel
          width: Math.max(Style.space(40), titleRow.width - iconBtn.width - (busCloseBtn.visible ? busCloseBtn.width + Style.space(12) : Style.space(6)))
          anchors.verticalCenter: parent.verticalCenter
          text: Model.sanitizeText(root.nodeData ? root.nodeData.label : "", 32)
          font.pixelSize: Style.font.body
          font.bold: true
          color: root.isMuted ? Commons.Color.muted : Commons.Color.popups.text
        }

        Rectangle {
          id: busCloseBtn
          visible: root.isBus && !root.isSource
          width: Style.space(18)
          height: Style.space(18)
          radius: Style.space(3)
          anchors.verticalCenter: parent.verticalCenter
          color: closeMouse.containsMouse ? Util.alpha(Commons.Color.urgent, 0.22) : "transparent"

          PlainText {
            anchors.centerIn: parent
            text: "󰅖"
            font.pixelSize: Style.font.caption
            color: closeMouse.containsMouse ? Commons.Color.urgent : Commons.Color.muted
          }

          MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.removeBusRequested(root.nodeData)
          }
        }
      }

      // Middle row: status / channel metadata + live volume percent (with generous 8px gap)
      Item {
        id: metaRow
        anchors.top: titleRow.bottom
        anchors.topMargin: Style.space(2)
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(15)

        Rectangle {
          id: stateDot
          width: Style.space(5)
          height: Style.space(5)
          radius: width / 2
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          color: root.isMuted
            ? Commons.Color.urgent
            : (root.isRunning ? Commons.Color.accent : Util.alpha(Commons.Color.muted, 0.45))
        }

        PlainText {
          anchors.left: stateDot.right
          anchors.leftMargin: Style.space(5)
          anchors.right: volReadout.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: root.tagLine()
          font.pixelSize: Style.font.caption
          color: root.isMuted ? Commons.Color.urgent : Commons.Color.muted
        }

        PlainText {
          id: volReadout
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.isMuted ? "0%" : Model.formatVolumePercent(root.volumeVal)
          font.pixelSize: Style.font.caption
          color: root.isMuted
            ? Commons.Color.urgent
            : (root.volumeVal > 1.01
              ? Commons.Color.warning
              : ((cardHover.hovered || volMouse.pressed) ? Commons.Color.popups.text : Util.alpha(Commons.Color.muted, 0.85)))
        }
      }

      // Bottom interactive 4px volume rail
      Item {
        id: volTrackHit
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: Style.space(10)

        Rectangle {
          id: volTrack
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          anchors.right: parent.right
          height: Style.space(3)
          radius: height / 2
          color: Util.alpha(Commons.Color.popups.text, root.isLightTheme ? 0.16 : 0.14)

          Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1.0, root.isMuted ? 0 : root.volumeVal)))
            radius: parent.radius
            color: root.isMuted
              ? Commons.Color.urgent
              : (root.isRunning || root.plugged ? root.plugColor : Util.alpha(Commons.Color.popups.text, 0.45))

            Behavior on width {
              enabled: !volMouse.pressed
              NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }
          }
        }

        MouseArea {
          id: volMouse
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          function applyAt(mx) {
            if (!root.nodeData || !root.nodeData.nodeId || width <= 0) return
            var raw = mx / width
            var ratio = Math.max(0, Math.min(1.0, LayoutMirroring.enabled ? (1.0 - raw) : raw))
            root.volumeChanged(root.nodeData, Model.clampVolume(ratio))
          }
          onPressed: function(mouse) { applyAt(mouse.x) }
          onPositionChanged: function(mouse) { if (pressed) applyAt(mouse.x) }
        }
      }
    }

    // Machined 3.5mm Patch Jack Socket on the Patch-Well edge (center at jackCenterInset = 17px from edge)
    Item {
      id: jackWell
      width: Style.space(34)
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.right: root.isSource ? parent.right : undefined
      anchors.left: root.isSource ? undefined : parent.left

      Rectangle {
        anchors.centerIn: jackSocket
        width: jackSocket.width + Style.space(8)
        height: jackSocket.height + Style.space(8)
        radius: width / 2
        color: "transparent"
        border.width: Style.space(1)
        border.color: root.armed
          ? Commons.Color.accent
          : (root.compatibleTarget ? Util.alpha(Commons.Color.accent, 0.65) : "transparent")
        opacity: (root.armed || root.compatibleTarget || jackMouse.containsMouse) ? 0.95 : 0
        Behavior on opacity {
          NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
        }
      }

      Rectangle {
        id: jackSocket
        anchors.centerIn: parent
        width: Style.space(18)
        height: Style.space(18)
        radius: width / 2
        color: Commons.Color.popups.background
        border.width: Style.space(2)
        border.color: root.armed
          ? Commons.Color.accent
          : (root.plugged
            ? root.plugColor
            : (root.compatibleTarget || jackMouse.containsMouse
              ? Commons.Color.popups.text
              : Util.alpha(Commons.Color.popups.text, 0.38)))

        Rectangle {
          anchors.centerIn: parent
          width: root.plugged || root.armed ? Style.space(8) : Style.space(6)
          height: width
          radius: width / 2
          color: root.armed
            ? Commons.Color.accent
            : (root.plugged ? root.plugColor : Util.alpha(Commons.Color.popups.text, 0.24))
          Behavior on width {
            NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
          }
        }
      }

      // Multi-cable split/merge indicator when 2+ cables share this jack (clean 4px gap above armed halo)
      Rectangle {
        visible: root.cableCount >= 2
        anchors.top: parent.top
        anchors.topMargin: Style.space(2)
        anchors.horizontalCenter: jackSocket.horizontalCenter
        height: Style.space(12)
        width: multiTxt.implicitWidth + Style.space(6)
        radius: Style.space(3)
        color: Util.alpha(root.plugColor, root.isLightTheme ? 0.16 : 0.22)
        border.width: Style.space(1)
        border.color: Util.alpha(root.plugColor, 0.55)

        PlainText {
          id: multiTxt
          anchors.centerIn: parent
          text: root.cableCount + "×"
          font.pixelSize: Math.max(8, Style.font.caption - 2)
          font.bold: true
          color: root.plugColor
        }
      }

      MouseArea {
        id: jackMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        property bool dragged: false
        property real pressX: 0
        property real pressY: 0

        onPressed: function(mouse) {
          dragged = false
          pressX = mouse.x
          pressY = mouse.y
          root.rowFocused(root.nodeData, root.side)
        }

        onPositionChanged: function(mouse) {
          if (!pressed) return
          var dist = Math.hypot(mouse.x - pressX, mouse.y - pressY)
          var pt = jackMouse.mapToItem(null, mouse.x, mouse.y)
          if (!dragged && dist > 6) {
            dragged = true
            root.jackDragStarted(root.nodeData, root.side, pt.x, pt.y)
          } else if (dragged) {
            root.jackDragMoved(pt.x, pt.y)
          }
        }

        onReleased: function(mouse) {
          if (dragged) {
            var pt = jackMouse.mapToItem(null, mouse.x, mouse.y)
            root.jackDragReleased(pt.x, pt.y)
          } else {
            root.jackClicked(root.nodeData, root.side)
          }
          dragged = false
        }
      }
    }
  }
}
