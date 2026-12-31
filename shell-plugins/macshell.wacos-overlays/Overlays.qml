import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OverlayModel.js" as OverlayModel

Item {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")

  property bool overlayShown: false
  property string activeMode: ""
  property string quicklookPath: ""
  property bool dryRun: false
  property bool powerCountdown: false

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function openMode(mode, options) {
    var m = String(mode || "").trim().toLowerCase()
    var opts = options || ({})
    if (m === "missioncontrol" || m === "mission-control" || m === "mission") m = "mission-control"
    else if (m === "spaces" || m === "espacos") m = "spaces"
    else if (m === "appswitcher" || m === "app-switcher" || m === "switcher") m = "app-switcher"
    else if (m === "notifications" || m === "notificacoes" || m === "nc") m = "notifications"
    else if (m === "power" || m === "shutdown" || m === "desligar") m = "power"
    else if (m === "quicklook" || m === "ql") m = "quicklook"
    else if (m === "assistant" || m === "siri") m = "assistant"
    else m = "mission-control"

    root.dryRun = !!opts.dryRun
    root.powerCountdown = !!opts.countdown
    root.activeMode = m
    root.overlayShown = true

    if (m === "mission-control" || m === "spaces") {
      mcView.focusedSpaceId = -1
      mcView.filterAllSpaces = false
      mcView.selectedIndex = 0
      mcView.refreshData()
    } else if (m === "app-switcher") {
      switcherView.refreshData()
    } else if (m === "notifications") {
      ncView.refreshData()
    } else if (m === "power") {
      powerView.resetDialog(root.powerCountdown)
    } else if (m === "quicklook") {
      var target = OverlayModel.sanitizePath(opts.path || root.quicklookPath)
      root.quicklookPath = target
      qlView.loadPath(target)
    } else if (m === "assistant") {
      assistantView.prepareOpen()
    }

    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function toggleMode(mode, options) {
    if (root.overlayShown && root.activeMode === mode) {
      dismiss()
      return "closed"
    }
    openMode(mode, options)
    return "open"
  }

  // Omarchy overlay contract: open(payloadJson), close(), dismiss(), toggle()
  function open(payloadJson) {
    var payload = OverlayModel.parseJsonSafe(String(payloadJson || ""), ({}))
    var mode = payload && payload.mode ? String(payload.mode) : "mission-control"
    openMode(mode, payload || ({}))
  }

  function close() {
    root.overlayShown = false
    root.activeMode = ""
  }

  function dismiss() {
    close()
    if (root.shell && typeof root.shell.hide === "function") {
      root.shell.hide((root.manifest && root.manifest.id) || "macshell.wacos-overlays")
    }
  }

  function toggle() {
    if (root.overlayShown) dismiss()
    else openMode("mission-control", ({}))
  }

  ShellIpc {
    target: "wacos-overlays"

    function missionControl(): string {
      return root.toggleMode("mission-control", ({}))
    }

    function spaces(): string {
      return root.toggleMode("spaces", ({}))
    }

    function appSwitcher(): string {
      return root.toggleMode("app-switcher", ({}))
    }

    function appSwitcherNext(): string {
      if (!root.overlayShown || root.activeMode !== "app-switcher") {
        root.openMode("app-switcher", ({}))
        return "open"
      }
      switcherView.selectNext()
      return "next"
    }

    function notifications(): string {
      return root.toggleMode("notifications", ({}))
    }

    function power(): string {
      return root.toggleMode("power", ({}))
    }

    function powerCountdown(): string {
      root.openMode("power", ({ countdown: true }))
      return "open"
    }

    function quicklook(path: string): string {
      var clean = OverlayModel.sanitizePath(path)
      if (!clean) return "missing-path"
      root.openMode("quicklook", ({ path: clean }))
      return "open"
    }

    function assistant(): string {
      return root.toggleMode("assistant", ({}))
    }

    function toggle(mode: string): string {
      return root.toggleMode(mode, ({}))
    }

    function close(): string {
      root.dismiss()
      return "closed"
    }

    function status(): string {
      return JSON.stringify({
        open: root.overlayShown,
        mode: root.activeMode,
        quicklookPath: root.quicklookPath
      })
    }
  }

  OverlayWindow {
    id: overlayWin
    shown: root.overlayShown
    shownLayer: WlrLayer.Overlay
    shownKeyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "macshell-wacos-overlays"

    // Translucent tinted backdrop scrim
    Rectangle {
      id: scrim
      anchors.fill: parent
      color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, root.activeMode === "notifications" ? 0.24 : 0.48)
      opacity: root.overlayShown ? 1 : 0
      Behavior on opacity {
        NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
      }
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: root.overlayShown

      Keys.onPressed: function(event) {
        if (root.activeMode === "mission-control" || root.activeMode === "spaces") {
          mcView.handleKey(event)
        } else if (root.activeMode === "app-switcher") {
          switcherView.handleKey(event)
        } else if (root.activeMode === "notifications") {
          ncView.handleKey(event)
        } else if (root.activeMode === "power") {
          powerView.handleKey(event)
        } else if (root.activeMode === "quicklook") {
          qlView.handleKey(event)
        } else if (root.activeMode === "assistant") {
          assistantView.handleKey(event)
        } else if (event.key === Qt.Key_Escape) {
          root.dismiss()
          event.accepted = true
        }
      }

      MissionControlView {
        id: mcView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        spacesOnly: root.activeMode === "spaces"
        visible: root.activeMode === "mission-control" || root.activeMode === "spaces"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(180)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        onDismissRequested: root.dismiss()
      }

      AppSwitcherView {
        id: switcherView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        visible: root.activeMode === "app-switcher"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(120)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        onDismissRequested: root.dismiss()
      }

      NotificationCenterView {
        id: ncView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        drawerOpen: root.overlayShown && root.activeMode === "notifications"
        visible: root.activeMode === "notifications"
        onDismissRequested: root.dismiss()
      }

      PowerDialogView {
        id: powerView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        visible: root.activeMode === "power"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(160)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        onDismissRequested: root.dismiss()
      }

      QuickLookView {
        id: qlView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        visible: root.activeMode === "quicklook"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(160)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        onDismissRequested: root.dismiss()
      }

      AssistantView {
        id: assistantView
        anchors.fill: parent
        strings: strings
        dryRun: root.dryRun
        visible: root.activeMode === "assistant"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale {
          NumberAnimation {
            duration: Style.duration(160)
            easing.type: Easing.Bezier
            easing.bezierCurve: Style.easeOut
          }
        }
        onDismissRequested: root.dismiss()
      }
    }
  }
}
