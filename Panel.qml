import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PatchModel.js" as Model

// Omarchy Shell Bar Widget & KeyboardPanel for Patchbay (thecountwaits.patchbay).
// Runs zero timers and zero background processes while closed.
Panel {
  id: root
  moduleName: "thecountwaits.patchbay"
  ipcTarget: "thecountwaits.patchbay"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Settings read cleanly from shell.json
  readonly property bool showPatchCount: setting("showPatchCount", true) !== false
  property bool showHardwareMonitors: setting("showHardwareMonitors", false) === true
  readonly property bool animateSignal: setting("animateSignal", true) !== false

  // Testable / inspectable properties (also compatible with `omarchy agent look plugin --set`)
  property int activeCableCount: 0
  property int virtualBusCount: 0
  property bool hasLiveAudio: false
  property bool previewMode: false

  // Live PipeWire snapshot state
  property var sources: []
  property var destinations: []
  property var cables: []
  property var scenes: []
  property bool pipewireReady: true
  property bool busy: false
  property string errorMessage: ""
  property string statusMessage: ""

  readonly property string ctlScript: {
    var url = String(Qt.resolvedUrl("patchbay-ctl.py"))
    return url.indexOf("file://") === 0 ? decodeURIComponent(url.slice(7)) : url
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function barText() {
    if (showPatchCount && activeCableCount > 0) {
      return "󱡬 " + Commons.I18n.formatNumber(activeCableCount)
    }
    return "󱡬"
  }

  function barTooltip() {
    if (activeCableCount > 0) {
      return Model.sanitizeText(strings.tn("tooltip.active", activeCableCount).arg(Commons.I18n.formatNumber(activeCableCount)), 80)
    }
    return Model.sanitizeText(strings.t("tooltip.idle"), 80)
  }

  function setStatus(msg) {
    statusMessage = Model.sanitizeText(msg, 64)
    statusClearTimer.restart()
  }

  Timer {
    id: statusClearTimer
    interval: 3200
    repeat: false
    onTriggered: root.statusMessage = ""
  }

  // Refresh PipeWire graph ONLY while panel is open (every 2.5s to catch new streams)
  Timer {
    id: liveRefreshTimer
    interval: 2500
    repeat: true
    running: root.opened && !root.previewMode
    onTriggered: root.refreshGraph()
  }

  onOpenedChanged: {
    if (opened) {
      refreshGraph()
    } else if (panel.loadedContent && panel.loadedContent.board) {
      panel.loadedContent.board.clearArm()
      panel.loadedContent.board.scenesOpen = false
    }
  }

  function applySnapshot(data) {
    if (!data || typeof data !== "object") return
    root.pipewireReady = data.pipewireReady !== false
    root.previewMode = !!data.previewMode
    root.errorMessage = data.ok === false ? Model.sanitizeText(data.error || "", 120) : ""
    root.sources = Array.isArray(data.sources) ? data.sources : []
    root.destinations = Array.isArray(data.destinations) ? data.destinations : []
    root.cables = Array.isArray(data.cables) ? data.cables : []
    root.scenes = Array.isArray(data.scenes) ? data.scenes : []
    root.activeCableCount = root.cables.length
    root.virtualBusCount = Array.isArray(data.buses) ? data.buses.length : 0
    var live = false
    for (var i = 0; i < root.cables.length; i++) {
      if (root.cables[i] && root.cables[i].active) { live = true; break }
    }
    root.hasLiveAudio = live
  }

  function refreshGraph() {
    if (snapshotProc.running) return
    root.busy = true
    var args = ["python3", root.ctlScript, root.previewMode ? "demo-snapshot" : "snapshot"]
    if (root.showHardwareMonitors) args.push("--monitors")
    snapshotProc.buffer = ""
    snapshotProc.command = args
    snapshotProc.running = true
  }

  function runAction(args, onSuccess) {
    if (actionProc.running) return
    actionProc.buffer = ""
    actionProc.pendingCallback = onSuccess || null
    actionProc.command = ["python3", root.ctlScript].concat(args)
    actionProc.running = true
  }

  Process {
    id: snapshotProc
    property string buffer: ""
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) { snapshotProc.buffer += chunk }
    }
    onExited: function(exitCode) {
      root.busy = false
      var raw = snapshotProc.buffer.trim()
      if (!raw) {
        if (exitCode !== 0) {
          root.pipewireReady = false
          root.errorMessage = strings.t("error.pipewire")
        }
        return
      }
      try {
        root.applySnapshot(JSON.parse(raw))
      } catch (e) {
        root.pipewireReady = false
        root.errorMessage = strings.t("error.pipewire")
      }
    }
  }

  Process {
    id: actionProc
    property string buffer: ""
    property var pendingCallback: null
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) { actionProc.buffer += chunk }
    }
    onExited: function(exitCode) {
      var raw = actionProc.buffer.trim()
      var parsed = null
      try { if (raw) parsed = JSON.parse(raw) } catch (e) { parsed = null }
      if (parsed && parsed.ok && typeof pendingCallback === "function") {
        pendingCallback(parsed)
      } else if (parsed && parsed.error) {
        root.setStatus(parsed.error)
      } else if (exitCode !== 0) {
        root.setStatus(strings.t("error.pipewire"))
      }
      pendingCallback = null
      Qt.callLater(root.refreshGraph)
    }
  }

  // Bar Button — stays calm in standard barForeground for regular audio cables,
  // reserving active highlight strictly for live Virtual Studio Buses.
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText()
    active: root.virtualBusCount > 0
    tooltipText: root.barTooltip()
    centerFigures: root.showPatchCount && root.activeCableCount > 0
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refreshGraph()
      } else {
        root.toggle()
      }
    }
  }

  // Keyboard-driven Omarchy Shell Panel
  KeyboardPanel {
    id: panel
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.opened
    popoutSwitching: root.popoutSwitching
    popoutSwitchClosing: root.popoutSwitchClosing
    focusTarget: panel.loadedContent ? panel.loadedContent.keyCatcher : null
    contentWidth: panel.fittedContentWidth(panel.loadedContent ? panel.loadedContent.implicitWidth : Style.space(664))
    contentHeight: panel.fittedContentHeight(panel.loadedContent ? panel.loadedContent.implicitHeight : Style.space(340))

    content: Component {
      Item {
        id: contentRoot
        property alias keyCatcher: catcher
        property alias board: patchBoard

        implicitWidth: patchBoard.implicitWidth
        implicitHeight: patchBoard.implicitHeight

        PanelKeyCatcher {
          id: catcher
          anchors.fill: parent
          blocked: patchBoard.textInputFocused

          onMoveRequested: function(dx, dy) { patchBoard.moveCursor(dx, dy) }
          onTabRequested: function() { patchBoard.moveCursor(1, 0) }
          onActivateRequested: function() { patchBoard.activateFocused() }
          onDeleteRequested: function() { patchBoard.unplugFocused() }
          onCloseRequested: function() {
            if (patchBoard.armedKey !== "") {
              patchBoard.clearArm()
            } else if (patchBoard.scenesOpen) {
              patchBoard.scenesOpen = false
            } else {
              root.close()
            }
          }
          onTextKey: function(ch) {
            var k = String(ch || "").toLowerCase()
            if (k === "m") patchBoard.muteFocused()
            else if (k === "+" || k === "=") patchBoard.stepVolumeFocused(0.05)
            else if (k === "-") patchBoard.stepVolumeFocused(-0.05)
            else if (k === "v") root.runAction(["create-bus"], function(res) {
              root.setStatus(strings.t("status.busCreated").arg(res.label || "Bus"))
            })
            else if (k === "s") patchBoard.scenesOpen = !patchBoard.scenesOpen
            else if (k === "r") root.refreshGraph()
          }

          PatchBoard {
            id: patchBoard
            anchors.fill: parent
            strings: strings
            sources: root.sources
            destinations: root.destinations
            cables: root.cables
            scenes: root.scenes
            pipewireReady: root.pipewireReady
            previewMode: root.previewMode
            showHardwareMonitors: root.showHardwareMonitors
            animateSignal: root.animateSignal
            panelOpen: root.opened
            busy: root.busy
            errorMessage: root.errorMessage
            statusMessage: root.statusMessage

            onPatchRequested: function(sNode, dNode) {
              if (root.previewMode) return
              root.runAction(["link", JSON.stringify(sNode.ports), JSON.stringify(dNode.ports)], function() {
                root.setStatus(strings.t("status.linked").arg(sNode.label).arg(dNode.label))
              })
            }
            onUnpatchRequested: function(sNode, dNode) {
              if (root.previewMode) return
              root.runAction(["unlink", JSON.stringify(sNode.ports), JSON.stringify(dNode.ports)], function() {
                root.setStatus(strings.t("status.unlinked").arg(sNode.label).arg(dNode.label))
              })
            }
            onMuteRequested: function(node) {
              if (root.previewMode || !node || !node.nodeId) return
              root.runAction(["mute", String(node.nodeId)])
            }
            onVolumeRequested: function(node, vol) {
              if (root.previewMode || !node || !node.nodeId) return
              root.runAction(["volume", String(node.nodeId), String(vol)])
            }
            onCreateBusRequested: function(name) {
              if (root.previewMode) return
              root.runAction(["create-bus", String(name || "")], function(res) {
                root.setStatus(strings.t("status.busCreated").arg(res.label || "Bus"))
              })
            }
            onRemoveBusRequested: function(node) {
              if (root.previewMode || !node) return
              var target = node.moduleId > 0 ? String(node.moduleId) : String(node.nodeName || "")
              root.runAction(["remove-bus", target], function() {
                root.setStatus(strings.t("status.busRemoved").arg(node.label || "Bus"))
              })
            }
            onToggleMonitorsRequested: {
              root.showHardwareMonitors = !root.showHardwareMonitors
              root.refreshGraph()
            }
            onRefreshRequested: root.refreshGraph()
            onSaveSceneRequested: function(name) {
              if (root.previewMode) return
              root.runAction(["save-scene", name], function(res) {
                root.setStatus(strings.t("status.sceneSaved").arg(name))
              })
            }
            onApplySceneRequested: function(name) {
              if (root.previewMode) return
              root.runAction(["apply-scene", name], function(res) {
                root.setStatus(strings.t("status.sceneApplied").arg(res.name || name).arg(Commons.I18n.formatNumber(res.applied || 0)))
              })
            }
            onDeleteSceneRequested: function(name) {
              if (root.previewMode) return
              root.runAction(["delete-scene", name], function() {
                root.setStatus(strings.t("status.sceneDeleted").arg(name))
              })
            }
          }
        }
      }
    }
  }
}
