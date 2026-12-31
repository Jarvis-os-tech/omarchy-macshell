import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

PanelWindow {
  id: overlay

  property var themeRoot: null
  property var strings: null
  property bool shown: false

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent
  readonly property color glassFill: themeRoot
    ? Util.alpha(Commons.Color.background, themeRoot.isDarkSurface ? 0.82 : 0.90)
    : Qt.rgba(0.06, 0.1, 0.14, 0.84)

  visible: shown
  color: "transparent"
  WlrLayershell.namespace: "wacos-widgets-gallery"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore
  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  // Click outside scrim closes gallery
  MouseArea {
    anchors.fill: parent
    onClicked: if (overlay.themeRoot) overlay.themeRoot.closeGallery()
  }

  component SegBtn: Rectangle {
    id: sb
    property string labelText: ""
    property bool selected: false
    signal clicked()

    Layout.fillWidth: true
    Layout.preferredHeight: Style.space(28)
    radius: Style.space(9)
    color: sb.selected
      ? Util.alpha(overlay.accentColor, 0.88)
      : (sbMouse.containsMouse
          ? Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.14 : 0.10)
          : Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.07 : 0.05))
    border.width: 1
    border.color: sb.selected
      ? Util.alpha(overlay.accentColor, 0.95)
      : Util.alpha(overlay.inkPrimary, 0.12)

    Behavior on color {
      ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
    }

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: sb.labelText
      color: sb.selected ? Commons.Color.background : overlay.inkPrimary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.weight: sb.selected ? Font.Bold : Font.Medium
    }

    MouseArea {
      id: sbMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sb.clicked()
    }
  }

  component ToggleRow: Rectangle {
    id: tr
    property string labelText: ""
    property string hintText: ""
    property bool checked: false
    signal toggled()

    Layout.fillWidth: true
    implicitHeight: Math.max(Style.space(34), trCol.implicitHeight + Style.space(12))
    radius: Style.space(12)
    color: trMouse.containsMouse
      ? Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.10 : 0.08)
      : Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.05 : 0.04)
    border.width: 1
    border.color: Util.alpha(overlay.inkPrimary, 0.10)

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(10)

      ColumnLayout {
        id: trCol
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: tr.labelText
          color: overlay.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.Medium
          elide: Text.ElideRight
        }

        Text {
          Layout.fillWidth: true
          visible: tr.hintText.length > 0
          textFormat: Text.PlainText
          text: tr.hintText
          color: overlay.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }
      }

      Rectangle {
        width: Style.space(34)
        height: Style.space(19)
        radius: height / 2
        color: tr.checked
          ? overlay.accentColor
          : Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.18 : 0.16)

        Behavior on color {
          ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
        }

        Rectangle {
          width: Style.space(15)
          height: Style.space(15)
          radius: height / 2
          y: Style.space(2)
          x: tr.checked ? (parent.width - width - Style.space(2)) : Style.space(2)
          color: Commons.Color.background

          Behavior on x {
            NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
          }
        }
      }
    }

    MouseArea {
      id: trMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: tr.toggled()
    }
  }

  // Translucent scrim
  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, overlay.isDark ? 0.36 : 0.22)
    opacity: overlay.shown ? 1 : 0
    Behavior on opacity {
      NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
    }
  }

  // Centered glass gallery card
  Rectangle {
    id: panel
    width: Math.min(parent.width - Style.space(32), Style.space(460))
    height: Math.min(parent.height - Style.space(64), panelScrollCol.implicitHeight + Style.space(86))
    anchors.centerIn: parent
    radius: Style.space(26)
    color: overlay.glassFill
    border.width: 1
    border.color: Util.alpha(overlay.inkPrimary, 0.22)
    clip: true
    focus: overlay.shown
    scale: overlay.shown ? 1.0 : 0.96
    opacity: overlay.shown ? 1.0 : 0.0

    Behavior on opacity {
      NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    Keys.onEscapePressed: if (overlay.themeRoot) overlay.themeRoot.closeGallery()

    // Swallow clicks inside the panel
    MouseArea { anchors.fill: parent }

    // Top specular glass highlight
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: Style.space(90)
      radius: parent.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, overlay.isDark ? 0.14 : 0.42) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: Style.space(18)
      spacing: Style.space(12)

      // Header
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: "\u{F0570}"
          color: overlay.accentColor
          font.family: Style.font.family
          font.pixelSize: Style.space(20)
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            text: overlay.strings ? overlay.strings.t("gallery.title") : "Widget Gallery"
            color: overlay.inkPrimary
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.weight: Font.Bold
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: overlay.strings ? overlay.strings.t("gallery.subtitle") : ""
            color: overlay.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        Rectangle {
          width: Style.space(28)
          height: Style.space(28)
          radius: height / 2
          color: closeMouse.containsMouse
            ? Util.alpha(overlay.inkPrimary, 0.20)
            : Util.alpha(overlay.inkPrimary, 0.08)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0156}"
            color: overlay.inkPrimary
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (overlay.themeRoot) overlay.themeRoot.closeGallery()
          }
        }
      }

      // Scrollable controls
      Flickable {
        id: flick
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: panelScrollCol.implicitHeight
        clip: true
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
          id: panelScrollCol
          width: flick.width
          spacing: Style.space(12)

          ToggleRow {
            labelText: overlay.strings ? overlay.strings.t("gallery.master") : "Show desktop widgets"
            checked: overlay.themeRoot ? overlay.themeRoot.widgetsVisible : true
            onToggled: if (overlay.themeRoot) overlay.themeRoot.setWidgetsVisible(!overlay.themeRoot.widgetsVisible)
          }

          // Layout size preset
          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.space(5)

            Text {
              textFormat: Text.PlainText
              text: overlay.strings ? overlay.strings.t("gallery.preset") : "Layout size"
              color: overlay.inkSecondary
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: Font.Bold
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)
              SegBtn {
                labelText: overlay.strings ? overlay.strings.t("gallery.preset.compact") : "Compact"
                selected: overlay.themeRoot && overlay.themeRoot.layoutPreset === "compact"
                onClicked: if (overlay.themeRoot) overlay.themeRoot.setPreset("compact")
              }
              SegBtn {
                labelText: overlay.strings ? overlay.strings.t("gallery.preset.medium") : "Medium"
                selected: overlay.themeRoot && overlay.themeRoot.layoutPreset === "medium"
                onClicked: if (overlay.themeRoot) overlay.themeRoot.setPreset("medium")
              }
              SegBtn {
                labelText: overlay.strings ? overlay.strings.t("gallery.preset.large") : "Large"
                selected: overlay.themeRoot && overlay.themeRoot.layoutPreset === "large"
                onClicked: if (overlay.themeRoot) overlay.themeRoot.setPreset("large")
              }
            }
          }

          // Position + Clock style row
          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(10)

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(5)
              Text {
                textFormat: Text.PlainText
                text: overlay.strings ? overlay.strings.t("gallery.position") : "Auto-arrange edge"
                color: overlay.inkSecondary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.weight: Font.Bold
              }
              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                SegBtn {
                  labelText: overlay.strings ? overlay.strings.t("gallery.side.left") : "Left"
                  selected: overlay.themeRoot && overlay.themeRoot.dockSide === "left"
                  onClicked: if (overlay.themeRoot) overlay.themeRoot.setSide("left")
                }
                SegBtn {
                  labelText: overlay.strings ? overlay.strings.t("gallery.side.right") : "Right"
                  selected: overlay.themeRoot && overlay.themeRoot.dockSide === "right"
                  onClicked: if (overlay.themeRoot) overlay.themeRoot.setSide("right")
                }
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(5)
              Text {
                textFormat: Text.PlainText
                text: overlay.strings ? overlay.strings.t("gallery.clockStyle") : "Clock style"
                color: overlay.inkSecondary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.weight: Font.Bold
              }
              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(6)
                SegBtn {
                  labelText: overlay.strings ? overlay.strings.t("clock.analog") : "Analog"
                  selected: overlay.themeRoot && overlay.themeRoot.clockMode === "analog"
                  onClicked: if (overlay.themeRoot) overlay.themeRoot.setClockMode("analog")
                }
                SegBtn {
                  labelText: overlay.strings ? overlay.strings.t("clock.digital") : "Digital"
                  selected: overlay.themeRoot && overlay.themeRoot.clockMode === "digital"
                  onClicked: if (overlay.themeRoot) overlay.themeRoot.setClockMode("digital")
                }
              }
            }
          }

          ToggleRow {
            labelText: overlay.strings ? overlay.strings.t("gallery.noteTint") : "Warm sticky-note tint"
            checked: overlay.themeRoot ? overlay.themeRoot.noteWarmTint : true
            onToggled: if (overlay.themeRoot) overlay.themeRoot.setNoteWarmTint(!overlay.themeRoot.noteWarmTint)
          }

          ToggleRow {
            labelText: overlay.strings ? overlay.strings.t("gallery.weatherNetwork") : "Live weather (HTTPS)"
            hintText: overlay.strings ? overlay.strings.t("weather.disclosure") : ""
            checked: overlay.themeRoot ? overlay.themeRoot.weatherEnabled : false
            onToggled: if (overlay.themeRoot) overlay.themeRoot.setWeatherEnabled(!overlay.themeRoot.weatherEnabled)
          }

          // Widget list with reorder + visibility toggles
          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.space(5)

            RowLayout {
              Layout.fillWidth: true
              Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: overlay.strings ? overlay.strings.t("gallery.widgets") : "Widgets"
                color: overlay.inkSecondary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.weight: Font.Bold
              }
              Text {
                textFormat: Text.PlainText
                text: overlay.strings && overlay.themeRoot
                  ? overlay.strings.tn("gallery.enabledCount", overlay.themeRoot.activeWidgetCount)
                      .arg(Commons.I18n.formatNumber(overlay.themeRoot.activeWidgetCount))
                  : ""
                color: overlay.accentColor
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.weight: Font.DemiBold
              }
            }

            Repeater {
              model: overlay.themeRoot ? overlay.themeRoot.widgetOrder : []
              Rectangle {
                id: wRow
                required property string modelData
                required property int index
                readonly property bool isOn: overlay.themeRoot ? overlay.themeRoot.isWidgetEnabled(modelData) : true
                readonly property int total: overlay.themeRoot ? overlay.themeRoot.widgetOrder.length : 0

                Layout.fillWidth: true
                Layout.preferredHeight: Style.space(34)
                radius: Style.space(10)
                color: Util.alpha(overlay.inkPrimary, overlay.isDark ? 0.06 : 0.05)
                border.width: 1
                border.color: wRow.isOn ? Util.alpha(overlay.accentColor, 0.25) : Util.alpha(overlay.inkPrimary, 0.08)

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(8)
                  spacing: Style.space(6)

                  Text {
                    textFormat: Text.PlainText
                    text: overlay.themeRoot ? overlay.themeRoot.glyphForWidget(wRow.modelData) : ""
                    color: wRow.isOn ? overlay.accentColor : overlay.inkSecondary
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                  }

                  Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: overlay.themeRoot ? overlay.themeRoot.titleForWidget(wRow.modelData) : wRow.modelData
                    color: wRow.isOn ? overlay.inkPrimary : overlay.inkSecondary
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                  }

                  Rectangle {
                    width: Style.space(22)
                    height: Style.space(22)
                    radius: height / 2
                    opacity: wRow.index > 0 ? 1.0 : 0.30
                    color: upM.containsMouse ? Util.alpha(overlay.inkPrimary, 0.16) : "transparent"
                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "\u{F005D}"
                      color: overlay.inkPrimary
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                    }
                    MouseArea {
                      id: upM
                      anchors.fill: parent
                      enabled: wRow.index > 0
                      hoverEnabled: true
                      cursorShape: wRow.index > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: if (overlay.themeRoot) overlay.themeRoot.moveWidget(wRow.modelData, -1)
                    }
                  }

                  Rectangle {
                    width: Style.space(22)
                    height: Style.space(22)
                    radius: height / 2
                    opacity: wRow.index < wRow.total - 1 ? 1.0 : 0.30
                    color: dnM.containsMouse ? Util.alpha(overlay.inkPrimary, 0.16) : "transparent"
                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "\u{F0045}"
                      color: overlay.inkPrimary
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                    }
                    MouseArea {
                      id: dnM
                      anchors.fill: parent
                      enabled: wRow.index < wRow.total - 1
                      hoverEnabled: true
                      cursorShape: wRow.index < wRow.total - 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                      onClicked: if (overlay.themeRoot) overlay.themeRoot.moveWidget(wRow.modelData, 1)
                    }
                  }

                  Rectangle {
                    width: Style.space(26)
                    height: Style.space(22)
                    radius: height / 2
                    color: wRow.isOn ? Util.alpha(overlay.accentColor, 0.28) : Util.alpha(overlay.inkPrimary, 0.10)
                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: wRow.isOn ? "\u{F0208}" : "\u{F0209}"
                      color: wRow.isOn ? overlay.accentColor : overlay.inkSecondary
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                    }
                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: if (overlay.themeRoot) overlay.themeRoot.toggleWidget(wRow.modelData)
                    }
                  }
                }
              }
            }
          }

          // Footer actions & privacy note
          RowLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)
            SegBtn {
              labelText: overlay.themeRoot && overlay.themeRoot.editMode
                ? (overlay.strings ? overlay.strings.t("plugin.done") : "Done")
                : (overlay.strings ? overlay.strings.t("plugin.edit") : "Edit layout")
              selected: overlay.themeRoot && overlay.themeRoot.editMode
              onClicked: if (overlay.themeRoot) overlay.themeRoot.toggleEdit()
            }
            SegBtn {
              labelText: overlay.strings ? overlay.strings.t("plugin.reset") : "Reset layout"
              onClicked: if (overlay.themeRoot) overlay.themeRoot.resetLayout()
            }
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: overlay.strings ? overlay.strings.t("gallery.privacyNote") : ""
            color: overlay.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }
    }
  }
}
