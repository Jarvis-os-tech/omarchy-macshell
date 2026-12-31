import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: view

  property var strings: null
  property bool dryRun: false
  property bool countdownActive: false
  property int countdownSeconds: 60
  property string pendingAction: ""
  property string statusNote: ""

  signal dismissRequested()

  function t(key) {
    return strings ? strings.t(key) : key
  }

  function fmt(tpl, val) {
    var s = String(tpl || "")
    return s.indexOf("%1") >= 0 ? s.arg(val) : s
  }

  function resetDialog(enableCountdown) {
    pendingAction = ""
    statusNote = dryRun ? t("power.dryRun") : ""
    countdownSeconds = 60
    countdownActive = !!enableCountdown && !dryRun
  }

  function labelForAction(actionId) {
    switch (actionId) {
      case "sleep": return t("power.sleep")
      case "restart": return t("power.restart")
      case "shutdown": return t("power.shutdown")
      case "lock": return t("power.lock")
      case "logout": return t("power.logout")
      default: return actionId
    }
  }

  function isDestructive(actionId) {
    return actionId === "restart" || actionId === "shutdown" || actionId === "logout"
  }

  function requestAction(actionId) {
    if (actionId === "cancel") {
      countdownActive = false
      pendingAction = ""
      dismissRequested()
      return
    }
    countdownActive = false
    if (isDestructive(actionId) && pendingAction !== actionId) {
      pendingAction = actionId
      return
    }
    executeAction(actionId)
  }

  function executeAction(actionId) {
    pendingAction = ""
    countdownActive = false
    if (dryRun) {
      statusNote = t("power.dryRun")
      return
    }
    if (actionId === "lock") {
      Quickshell.execDetached(["omarchy-shell", "lock", "lock"])
    } else if (actionId === "sleep") {
      Quickshell.execDetached(["systemctl", "suspend"])
    } else if (actionId === "restart") {
      Quickshell.execDetached(["systemctl", "reboot"])
    } else if (actionId === "shutdown") {
      Quickshell.execDetached(["systemctl", "poweroff"])
    } else if (actionId === "logout") {
      Quickshell.execDetached(["hyprctl", "dispatch", "exit"])
    }
    dismissRequested()
  }

  function handleKey(event) {
    var key = event.key
    if (key === Qt.Key_Escape) {
      if (pendingAction.length > 0) {
        pendingAction = ""
        event.accepted = true
        return
      }
      countdownActive = false
      dismissRequested()
      event.accepted = true
      return
    }
    if (key === Qt.Key_Return || key === Qt.Key_Enter) {
      if (pendingAction.length > 0) {
        executeAction(pendingAction)
      } else {
        requestAction("shutdown")
      }
      event.accepted = true
      return
    }
    if (key === Qt.Key_S) {
      requestAction("sleep")
      event.accepted = true
    } else if (key === Qt.Key_R) {
      requestAction("restart")
      event.accepted = true
    } else if (key === Qt.Key_L) {
      requestAction("lock")
      event.accepted = true
    } else if (key === Qt.Key_O) {
      requestAction("logout")
      event.accepted = true
    }
  }

  // Only runs when explicitly opened with countdown mode (never idle).
  Timer {
    id: shutdownTimer
    interval: 1000
    repeat: true
    running: view.countdownActive && view.visible
    onTriggered: {
      if (view.countdownSeconds > 1) {
        view.countdownSeconds -= 1
      } else {
        view.countdownActive = false
        view.executeAction("shutdown")
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    onClicked: {
      view.countdownActive = false
      view.pendingAction = ""
      view.dismissRequested()
    }
  }

  GlassCard {
    id: dialog
    anchors.centerIn: parent
    width: Math.min(view.width - Style.space(48), Style.space(448))
    height: bodyCol.implicitHeight + Style.space(44)
    radiusScale: 1.8
    glassOpacity: 0.88

    MouseArea { anchors.fill: parent }

    Column {
      id: bodyCol
      anchors.fill: parent
      anchors.margins: Style.space(22)
      spacing: Style.space(16)

      // Header icon + title
      Row {
        width: parent.width
        spacing: Style.space(14)

        Rectangle {
          width: Style.space(48)
          height: Style.space(48)
          radius: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.22)
          border.width: 1
          border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.45)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0425}"
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.display
          }
        }

        Column {
          width: parent.width - Style.space(62)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: view.pendingAction.length > 0
              ? view.fmt(view.t("power.confirmAction"), view.labelForAction(view.pendingAction))
              : view.t("power.title")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            wrapMode: Text.WordWrap
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: view.pendingAction.length > 0
              ? view.t("power.confirmHint")
              : (view.countdownActive
                ? view.fmt(view.t("power.countdown"), Commons.I18n.formatNumber(view.countdownSeconds))
                : view.t("power.subtitle"))
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }
        }
      }

      Text {
        width: parent.width
        visible: view.statusNote.length > 0
        textFormat: Text.PlainText
        text: view.statusNote
        color: Commons.Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        horizontalAlignment: Text.AlignHCenter
      }

      // Confirmation view for destructive actions
      Row {
        width: parent.width
        visible: view.pendingAction.length > 0
        spacing: Style.space(10)

        GlassCard {
          width: Math.floor((parent.width - Style.space(10)) / 2)
          height: Style.space(38)
          radiusScale: 0.9
          glassOpacity: cancelConfirmMouse.containsMouse ? 0.8 : 0.55

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: view.t("power.cancel")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: cancelConfirmMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.pendingAction = ""
          }
        }

        GlassCard {
          width: Math.floor((parent.width - Style.space(10)) / 2)
          height: Style.space(38)
          radiusScale: 0.9
          tintColor: Commons.Color.urgent
          glassOpacity: execConfirmMouse.containsMouse ? 0.95 : 0.78
          hairline: true

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: view.labelForAction(view.pendingAction)
            color: Commons.Color.background
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }

          MouseArea {
            id: execConfirmMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.executeAction(view.pendingAction)
          }
        }
      }

      // Full macOS power actions grid
      Grid {
        width: parent.width
        visible: view.pendingAction.length === 0
        columns: 3
        spacing: Style.space(10)

        Repeater {
          model: [
            { id: "sleep", icon: "\u{F0904}", keyHint: "S", labelKey: "power.sleep", urgent: false },
            { id: "restart", icon: "\u{F0709}", keyHint: "R", labelKey: "power.restart", urgent: false },
            { id: "shutdown", icon: "\u{F0425}", keyHint: "\u21B5", labelKey: "power.shutdown", urgent: true },
            { id: "lock", icon: "\u{F033E}", keyHint: "L", labelKey: "power.lock", urgent: false },
            { id: "logout", icon: "\u{F0343}", keyHint: "O", labelKey: "power.logout", urgent: false },
            { id: "cancel", icon: "\u{F073A}", keyHint: "Esc", labelKey: "power.cancel", urgent: false }
          ]

          delegate: GlassCard {
            required property var modelData
            width: Math.floor((bodyCol.width - Style.space(20)) / 3)
            height: Style.space(76)
            radiusScale: 1.0
            tintColor: modelData.urgent ? Commons.Color.urgent : Commons.Color.popups.background
            glassOpacity: btnMouse.containsMouse ? 0.88 : (modelData.urgent ? 0.32 : 0.56)
            highlighted: btnMouse.containsMouse

            Column {
              anchors.centerIn: parent
              spacing: Style.space(6)

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: modelData.icon
                color: modelData.urgent && btnMouse.containsMouse ? Commons.Color.background : (modelData.urgent ? Commons.Color.urgent : Commons.Color.foreground)
                font.family: Style.font.family
                font.pixelSize: Style.font.title
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: view.t(modelData.labelKey)
                color: modelData.urgent && btnMouse.containsMouse ? Commons.Color.background : Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: modelData.urgent
              }
            }

            MouseArea {
              id: btnMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: view.requestAction(modelData.id)
            }
          }
        }
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: view.t("power.hint")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }
  }
}
