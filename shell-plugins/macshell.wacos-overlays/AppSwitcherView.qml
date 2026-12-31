import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OverlayModel.js" as OverlayModel

Item {
  id: view

  property var strings: null
  property bool dryRun: false
  property var appsData: []
  property int selectedIndex: 0

  signal dismissRequested()

  function t(key) {
    return strings ? strings.t(key) : key
  }

  function tn(key, count) {
    return strings ? strings.tn(key, count) : String(count)
  }

  function refreshData() {
    if (dryRun) return
    if (!clientsProc.running) clientsProc.running = true
  }

  function selectNext() {
    if (appsData.length > 0) {
      selectedIndex = (selectedIndex + 1) % appsData.length
    }
  }

  function selectPrev() {
    if (appsData.length > 0) {
      selectedIndex = (selectedIndex - 1 + appsData.length) % appsData.length
    }
  }

  function activateSelected() {
    if (appsData.length === 0 || selectedIndex < 0 || selectedIndex >= appsData.length) {
      dismissRequested()
      return
    }
    var target = appsData[selectedIndex]
    if (!dryRun && target && target.address) {
      Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + String(target.address)])
    }
    dismissRequested()
  }

  function closeSelected() {
    if (appsData.length === 0 || selectedIndex < 0 || selectedIndex >= appsData.length) return
    var target = appsData[selectedIndex]
    if (!dryRun && target && target.address) {
      Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + String(target.address)])
    }
    var next = []
    for (var i = 0; i < appsData.length; i++) {
      if (i !== selectedIndex) next.push(appsData[i])
    }
    appsData = next
    if (selectedIndex >= appsData.length) selectedIndex = Math.max(0, appsData.length - 1)
  }

  function handleKey(event) {
    var key = Util.readingKey(event)
    if (key === Qt.Key_Escape) {
      dismissRequested()
      event.accepted = true
      return
    }
    if (key === Qt.Key_Tab || key === Qt.Key_Right) {
      if (event.modifiers & Qt.ShiftModifier) selectPrev()
      else selectNext()
      event.accepted = true
      return
    }
    if (key === Qt.Key_Backtab || key === Qt.Key_Left) {
      selectPrev()
      event.accepted = true
      return
    }
    if (key === Qt.Key_Return || key === Qt.Key_Enter) {
      activateSelected()
      event.accepted = true
      return
    }
    if (key === Qt.Key_Q) {
      closeSelected()
      event.accepted = true
      return
    }
  }

  Process {
    id: clientsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = OverlayModel.parseJsonSafe(String(text || ""), [])
        var list = OverlayModel.buildAppSwitcherList(parsed)
        view.appsData = list
        // macOS Cmd+Tab pre-selects the second most recently used app when available.
        view.selectedIndex = list.length > 1 ? 1 : 0
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    onClicked: view.dismissRequested()
  }

  GlassCard {
    id: pill
    anchors.centerIn: parent
    width: Math.min(view.width - Style.space(64), Math.max(Style.space(340), contentCol.implicitWidth + Style.space(40)))
    height: contentCol.implicitHeight + Style.space(32)
    radiusScale: 1.8
    glassOpacity: 0.84

    MouseArea { anchors.fill: parent }

    Column {
      id: contentCol
      anchors.centerIn: parent
      spacing: Style.space(12)

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: view.appsData.length === 0
        textFormat: Text.PlainText
        text: view.t("switcher.empty")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: view.appsData.length > 0
        spacing: Style.space(10)

        Repeater {
          model: view.appsData.slice(0, 10)

          delegate: Item {
            required property var modelData
            required property int index
            width: Style.space(86)
            height: Style.space(98)

            Rectangle {
              anchors.fill: parent
              radius: Math.max(Style.space(12), Math.round(Style.cornerRadius * 1.1))
              color: index === view.selectedIndex
                ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.28)
                : (itemMouse.containsMouse
                  ? Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.1)
                  : "transparent")
              border.width: index === view.selectedIndex ? 2 : 0
              border.color: Commons.Color.accent
            }

            Column {
              anchors.centerIn: parent
              spacing: Style.space(6)
              width: parent.width - Style.space(10)

              Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Style.space(52)
                height: Style.space(52)
                radius: Style.space(14)
                color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.1)

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: OverlayModel.iconGlyphForClass(modelData.appClass)
                  color: index === view.selectedIndex ? Commons.Color.accent : Commons.Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.display
                }

                Rectangle {
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.margins: -Style.space(3)
                  visible: modelData.windowCount > 1
                  width: Style.space(18)
                  height: Style.space(18)
                  radius: width / 2
                  color: Commons.Color.accent

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: Commons.I18n.formatNumber(modelData.windowCount)
                    color: Commons.Color.background
                    font.family: Style.font.family
                    font.pixelSize: Math.max(9, Style.font.bodySmall - 2)
                    font.bold: true
                  }
                }
              }

              Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: modelData.appClass
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: index === view.selectedIndex
                elide: Text.ElideRight
              }
            }

            MouseArea {
              id: itemMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: view.selectedIndex = index
              onClicked: {
                view.selectedIndex = index
                view.activateSelected()
              }
            }
          }
        }
      }

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: view.appsData.length > 0 && view.selectedIndex >= 0 && view.selectedIndex < view.appsData.length
        width: Math.min(view.width - Style.space(120), Style.space(520))
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: view.appsData[view.selectedIndex] ? view.appsData[view.selectedIndex].title : ""
        color: Commons.Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
        elide: Text.ElideRight
      }

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: view.t("switcher.hint")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }
  }
}
