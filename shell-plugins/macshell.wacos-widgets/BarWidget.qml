import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "macshell.wacos-widgets"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var service: null
  property bool popupOpen: false
  property int previewActiveCount: 7
  property bool previewShown: true

  readonly property var svc: root.service || (root.bar && root.bar.shell ? root.bar.shell.serviceFor("macshell.wacos-widgets") : null)
  readonly property bool widgetsShown: root.svc ? root.svc.widgetsVisible : root.previewShown
  readonly property int activeCount: root.svc ? root.svc.activeWidgetCount : root.previewActiveCount
  readonly property string currentPreset: root.svc ? root.svc.layoutPreset : "medium"
  readonly property bool isEditing: root.svc ? root.svc.editMode : false

  function close() {
    popupOpen = false
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.widgetsShown ? "\u{F0570}" : "\u{F056E}"
    tooltipText: strings.t("plugin.tooltip")
    active: root.isEditing
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.svc) root.svc.setWidgetsVisible(!root.svc.widgetsVisible)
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
    contentWidth: popup.fittedContentWidth(Style.space(260))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    component ActionRow: Rectangle {
      id: ar
      property string iconGlyph: ""
      property string labelText: ""
      property string badgeText: ""
      property bool highlight: false
      signal clicked()

      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(30)
      radius: Style.space(8)
      color: ar.highlight
        ? Util.alpha(Commons.Color.accent, 0.22)
        : (arMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.10) : "transparent")

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.space(8)
        anchors.rightMargin: Style.space(8)
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: ar.iconGlyph
          color: ar.highlight ? Commons.Color.accent : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: ar.labelText
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.Medium
          elide: Text.ElideRight
        }

        Text {
          visible: ar.badgeText.length > 0
          textFormat: Text.PlainText
          text: ar.badgeText
          color: Util.alpha(Commons.Color.popups.text, 0.65)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      MouseArea {
        id: arMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ar.clicked()
      }
    }

    ColumnLayout {
      id: column
      width: parent.width
      spacing: Style.space(6)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(6)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: strings.t("plugin.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: strings.tn("bar.activeCount", root.activeCount).arg(Commons.I18n.formatNumber(root.activeCount))
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.DemiBold
        }
      }

      ActionRow {
        iconGlyph: root.widgetsShown ? "\u{F0208}" : "\u{F0209}"
        labelText: root.widgetsShown ? strings.t("plugin.hide") : strings.t("plugin.show")
        badgeText: root.widgetsShown ? strings.t("plugin.shown") : strings.t("plugin.hidden")
        highlight: root.widgetsShown
        onClicked: {
          if (root.svc) root.svc.setWidgetsVisible(!root.svc.widgetsVisible)
          root.popupOpen = false
        }
      }

      ActionRow {
        iconGlyph: "\u{F0570}"
        labelText: strings.t("plugin.gallery")
        onClicked: {
          if (root.svc) root.svc.openGallery()
          root.popupOpen = false
        }
      }

      ActionRow {
        iconGlyph: root.isEditing ? "\u{F012C}" : "\u{F03EB}"
        labelText: root.isEditing ? strings.t("plugin.done") : strings.t("plugin.edit")
        highlight: root.isEditing
        onClicked: {
          if (root.svc) root.svc.toggleEdit()
          root.popupOpen = false
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Style.space(2)
        spacing: Style.space(4)

        Repeater {
          model: ["compact", "medium", "large"]
          Rectangle {
            id: pChip
            required property string modelData
            readonly property bool selected: root.currentPreset === modelData
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(24)
            radius: Style.space(7)
            color: pChip.selected
              ? Util.alpha(Commons.Color.accent, 0.85)
              : Util.alpha(Commons.Color.popups.text, 0.08)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: strings.t("gallery.preset." + pChip.modelData)
              color: pChip.selected ? Commons.Color.background : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: pChip.selected ? Font.Bold : Font.Medium
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: if (root.svc) root.svc.setPreset(pChip.modelData)
            }
          }
        }
      }
    }
  }
}
