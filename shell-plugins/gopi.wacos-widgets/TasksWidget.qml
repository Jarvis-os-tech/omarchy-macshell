import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ tasksMaxHeight: 136 })
  property var tasks: []

  signal addTaskRequested(string taskText)
  signal toggleTaskRequested(string taskId)
  signal deleteTaskRequested(string taskId)
  signal clearDoneRequested()
  signal inputFocusChanged(bool hasFocus)

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property int remainingCount: {
    var c = 0
    for (var i = 0; i < tasks.length; i++) {
      if (tasks[i] && !tasks[i].done) c++
    }
    return c
  }
  readonly property bool hasDone: {
    for (var i = 0; i < tasks.length; i++) {
      if (tasks[i] && tasks[i].done) return true
    }
    return false
  }

  implicitHeight: mainCol.implicitHeight
  Layout.fillWidth: true

  function submitTask() {
    var clean = String(newTaskInput.text || "").trim()
    if (!clean) return
    widget.addTaskRequested(clean)
    newTaskInput.text = ""
  }

  ColumnLayout {
    id: mainCol
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(6)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: "\u{F05E0}"
        color: widget.accentColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.strings ? widget.strings.t("tasks.title") : "Reminders"
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      Text {
        visible: widget.tasks.length > 0
        textFormat: Text.PlainText
        text: widget.strings
          ? widget.strings.tn("tasks.remaining", widget.remainingCount).arg(Commons.I18n.formatNumber(widget.remainingCount))
          : String(widget.remainingCount)
        color: widget.remainingCount > 0 ? widget.accentColor : widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.DemiBold
      }

      Rectangle {
        visible: widget.hasDone
        radius: height / 2
        color: clrDoneMouse.containsMouse
          ? Util.alpha(widget.inkPrimary, 0.18)
          : Util.alpha(widget.inkPrimary, 0.08)
        implicitWidth: clrDoneTxt.implicitWidth + Style.space(10)
        implicitHeight: Style.space(17)

        Text {
          id: clrDoneTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: widget.strings ? widget.strings.t("tasks.clearDone") : "Clear done"
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        MouseArea {
          id: clrDoneMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: widget.clearDoneRequested()
        }
      }
    }

    // Inline add task bar
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(5)

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.space(26)
        radius: Style.space(9)
        color: Util.alpha(widget.inkPrimary, widget.isDark ? 0.08 : 0.06)
        border.width: 1
        border.color: newTaskInput.activeFocus
          ? Util.alpha(widget.accentColor, 0.72)
          : Util.alpha(widget.inkPrimary, 0.12)

        TextInput {
          id: newTaskInput
          anchors.fill: parent
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          verticalAlignment: TextInput.AlignVCenter
          color: widget.inkPrimary
          selectionColor: Util.alpha(widget.accentColor, 0.35)
          selectedTextColor: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          clip: true
          maximumLength: 200
          onActiveFocusChanged: widget.inputFocusChanged(activeFocus)
          Keys.onReturnPressed: widget.submitTask()
          Keys.onEnterPressed: widget.submitTask()
          Keys.onEscapePressed: focus = false
        }

        Text {
          anchors.fill: parent
          anchors.leftMargin: Style.space(8)
          anchors.rightMargin: Style.space(8)
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: widget.strings ? widget.strings.t("tasks.placeholder") : "Add a reminder…"
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          visible: newTaskInput.text.length === 0 && !newTaskInput.activeFocus
        }
      }

      Rectangle {
        width: Style.space(26)
        height: Style.space(26)
        radius: Style.space(9)
        color: addMouse.containsMouse
          ? Util.alpha(widget.accentColor, 0.34)
          : Util.alpha(widget.accentColor, 0.20)
        border.width: 1
        border.color: Util.alpha(widget.accentColor, 0.40)

        Behavior on color {
          ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
        }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "\u{F0415}"
          color: widget.accentColor
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        MouseArea {
          id: addMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: widget.submitTask()
        }
      }
    }

    // Empty hint
    Text {
      Layout.fillWidth: true
      visible: widget.tasks.length === 0
      horizontalAlignment: Text.AlignHCenter
      topPadding: Style.space(4)
      bottomPadding: Style.space(4)
      textFormat: Text.PlainText
      text: widget.strings ? widget.strings.t("tasks.empty") : "All caught up"
      color: widget.inkSecondary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    // Scrollable checklist
    Flickable {
      id: taskFlick
      Layout.fillWidth: true
      Layout.preferredHeight: Math.min(Style.space(widget.metrics.tasksMaxHeight || 136), taskListCol.implicitHeight)
      contentWidth: width
      contentHeight: taskListCol.implicitHeight
      clip: true
      visible: widget.tasks.length > 0
      flickableDirection: Flickable.VerticalFlick

      ColumnLayout {
        id: taskListCol
        width: taskFlick.width
        spacing: Style.space(3)

        Repeater {
          model: widget.tasks
          Rectangle {
            id: taskRow
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: Math.max(Style.space(24), rowText.implicitHeight + Style.space(8))
            radius: Style.space(8)
            color: rowMouse.containsMouse
              ? Util.alpha(widget.inkPrimary, widget.isDark ? 0.10 : 0.08)
              : Util.alpha(widget.inkPrimary, widget.isDark ? 0.04 : 0.03)

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(6)
              anchors.rightMargin: Style.space(6)
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: taskRow.modelData.done ? "\u{F05E0}" : "\u{F0766}"
                color: taskRow.modelData.done ? widget.accentColor : widget.inkSecondary
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                id: rowText
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: String(taskRow.modelData.text || "")
                color: taskRow.modelData.done ? widget.inkSecondary : widget.inkPrimary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.strikeout: !!taskRow.modelData.done
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
              }

              Rectangle {
                width: Style.space(18)
                height: Style.space(18)
                radius: height / 2
                opacity: rowMouse.containsMouse || delMouse.containsMouse ? 1.0 : 0.45
                color: delMouse.containsMouse ? Util.alpha(Commons.Color.urgent, 0.25) : "transparent"

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "\u{F01B4}"
                  color: delMouse.containsMouse ? Commons.Color.urgent : widget.inkSecondary
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }

                MouseArea {
                  id: delMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: widget.deleteTaskRequested(taskRow.modelData.id)
                }
              }
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              anchors.rightMargin: Style.space(22)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: widget.toggleTaskRequested(taskRow.modelData.id)
            }
          }
        }
      }
    }
  }
}
