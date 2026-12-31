import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "macshell.wacos-overlays"
  implicitWidth: triggerButton.implicitWidth
  implicitHeight: triggerButton.implicitHeight

  property bool popupOpen: false
  function close() { popupOpen = false }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function invokeOverlay(fnName) {
    root.popupOpen = false
    Quickshell.execDetached(["omarchy-shell", "wacos-overlays", fnName])
  }

  WidgetButton {
    id: triggerButton
    anchors.fill: parent
    bar: root.bar
    text: "\u{F056E}"
    tooltipText: strings.t("widget.tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.invokeOverlay("notifications")
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(236))
    contentHeight: popup.fittedContentHeight(menuCol.implicitHeight)

    Column {
      id: menuCol
      width: parent.width
      spacing: Style.space(2)

      Text {
        textFormat: Text.PlainText
        text: strings.t("widget.title")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: true
        leftPadding: Style.space(8)
        bottomPadding: Style.space(4)
      }

      Repeater {
        model: [
          { icon: "\u{F056E}", labelKey: "widget.missionControl", action: "missionControl" },
          { icon: "\u{F0570}", labelKey: "widget.spaces", action: "spaces" },
          { icon: "\u{F04E1}", labelKey: "widget.appSwitcher", action: "appSwitcher" },
          { icon: "\u{F009A}", labelKey: "widget.notifications", action: "notifications" },
          { icon: "\u{F0674}", labelKey: "widget.assistant", action: "assistant" },
          { icon: "\u{F0425}", labelKey: "widget.power", action: "power" }
        ]

        delegate: Rectangle {
          required property var modelData
          width: menuCol.width
          height: Style.space(32)
          radius: Style.space(6)
          color: rowMouse.containsMouse
            ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.18)
            : "transparent"

          Row {
            anchors.fill: parent
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            spacing: Style.space(10)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.icon
              color: rowMouse.containsMouse ? Commons.Color.accent : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: strings.t(modelData.labelKey)
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
            }
          }

          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.invokeOverlay(modelData.action)
          }
        }
      }
    }
  }
}
