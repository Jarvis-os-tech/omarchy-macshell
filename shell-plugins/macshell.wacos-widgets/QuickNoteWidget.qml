import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ noteHeight: 72 })
  property string noteText: ""
  property bool noteDirty: false

  signal noteEdited(string newText)
  signal noteFocusChanged(bool hasFocus)
  signal clearNoteRequested()

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  implicitHeight: mainCol.implicitHeight
  Layout.fillWidth: true

  onNoteTextChanged: {
    if (!noteEdit.activeFocus && noteEdit.text !== widget.noteText) {
      noteEdit.text = widget.noteText
    }
  }

  ColumnLayout {
    id: mainCol
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(5)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: "\u{F039A}"
        color: widget.accentColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.strings ? widget.strings.t("notes.title") : "Quick Note"
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        text: widget.noteDirty
          ? (widget.strings ? widget.strings.t("notes.saving") : "Saving…")
          : (noteEdit.text.length > 0 && widget.strings
              ? widget.strings.tn("notes.chars", noteEdit.text.length).arg(Commons.I18n.formatNumber(noteEdit.text.length))
              : "")
        color: widget.noteDirty ? widget.accentColor : Util.alpha(widget.inkSecondary, 0.8)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        visible: text.length > 0
      }

      Rectangle {
        width: Style.space(18)
        height: Style.space(18)
        radius: height / 2
        visible: noteEdit.text.length > 0
        color: clrMouse.containsMouse
          ? Util.alpha(Commons.Color.urgent, 0.25)
          : "transparent"

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "\u{F0156}"
          color: clrMouse.containsMouse ? Commons.Color.urgent : widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        MouseArea {
          id: clrMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            noteEdit.text = ""
            widget.clearNoteRequested()
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(widget.metrics.noteHeight || 72)
      radius: Style.space(12)
      color: Util.alpha(widget.inkPrimary, widget.isDark ? 0.08 : 0.06)
      border.width: 1
      border.color: noteEdit.activeFocus
        ? Util.alpha(widget.accentColor, 0.72)
        : Util.alpha(widget.inkPrimary, 0.12)
      clip: true

      Behavior on border.color {
        ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
      }

      Flickable {
        id: noteFlick
        anchors.fill: parent
        anchors.margins: Style.space(8)
        contentWidth: width
        contentHeight: Math.max(height, noteEdit.paintedHeight)
        clip: true
        flickableDirection: Flickable.VerticalFlick

        TextEdit {
          id: noteEdit
          width: noteFlick.width
          height: Math.max(noteFlick.height, paintedHeight)
          text: widget.noteText
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.Wrap
          color: widget.inkPrimary
          selectionColor: Util.alpha(widget.accentColor, 0.35)
          selectedTextColor: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          selectByMouse: true
          onTextChanged: widget.noteEdited(text)
          onActiveFocusChanged: widget.noteFocusChanged(activeFocus)
          onCursorRectangleChanged: {
            if (cursorRectangle.y < noteFlick.contentY) {
              noteFlick.contentY = cursorRectangle.y
            } else if (cursorRectangle.y + cursorRectangle.height > noteFlick.contentY + noteFlick.height) {
              noteFlick.contentY = cursorRectangle.y + cursorRectangle.height - noteFlick.height
            }
          }
          Keys.onEscapePressed: focus = false
        }

        Text {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          textFormat: Text.PlainText
          text: widget.strings ? widget.strings.t("notes.placeholder") : "Jot something down…"
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          visible: noteEdit.text.length === 0 && !noteEdit.activeFocus
        }
      }
    }
  }
}
