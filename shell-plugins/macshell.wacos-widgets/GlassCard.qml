import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: card

  property var themeRoot: null
  property var strings: null
  property string widgetId: ""
  property string widgetTitle: ""
  property string headerGlyph: ""
  property bool editMode: false
  property bool isDragging: false
  property bool warmTint: false
  property bool canMoveUp: false
  property bool canMoveDown: false
  property real cardRadius: Style.space(22)
  property real contentPadding: Style.space(12)
  property bool showHeader: true
  default property alias bodyContent: bodyContainer.data

  signal moveUpRequested(string id)
  signal moveDownRequested(string id)
  signal hideRequested(string id)
  signal dragStarted(string id, real sceneX, real sceneY)
  signal dragMoved(string id, real sceneX, real sceneY)
  signal dragFinished(string id)

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color baseFill: themeRoot ? themeRoot.glassFill : Qt.rgba(0.06, 0.1, 0.14, 0.56)
  readonly property color effectiveFill: warmTint
    ? Util.mix(baseFill, isDark ? Qt.rgba(0.95, 0.78, 0.28, baseFill.a) : Qt.rgba(1.0, 0.92, 0.58, baseFill.a), isDark ? 0.19 : 0.28)
    : baseFill
  readonly property color rimColor: themeRoot ? themeRoot.glassBorder : Qt.rgba(1, 1, 1, 0.20)
  readonly property color innerRim: Qt.rgba(1, 1, 1, isDark ? 0.10 : 0.45)
  readonly property color sheenTop: themeRoot ? themeRoot.specularTop : Qt.rgba(1, 1, 1, 0.18)
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  implicitHeight: contentCol.implicitHeight + card.contentPadding * 2
  radius: card.cardRadius
  color: card.effectiveFill
  border.width: card.isDragging ? 1.5 : 1
  border.color: (card.editMode || card.isDragging) ? Util.alpha(card.accentColor, card.isDragging ? 0.90 : 0.65) : card.rimColor
  scale: card.isDragging ? 1.02 : 1.0
  clip: true

  HoverHandler {
    id: cardHover
  }

  Behavior on border.color {
    ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }
  Behavior on scale {
    NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
  }

  // Subtle top specular highlight (Tahoe liquid glass sheen)
  Rectangle {
    anchors.fill: parent
    anchors.margins: 1
    radius: Math.max(0, card.radius - 1)
    color: "transparent"
    border.width: 1
    border.color: card.innerRim

    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: Math.min(parent.height * 0.52, Style.space(86))
      radius: parent.radius
      gradient: Gradient {
        GradientStop { position: 0.0; color: card.sheenTop }
        GradientStop { position: 0.38; color: Qt.rgba(1, 1, 1, card.isDark ? 0.03 : 0.10) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }
  }

  // Edit mode micro-controls chip row
  component EditBtn: Rectangle {
    id: eb
    property string glyph: ""
    property bool activeAction: true
    property bool danger: false
    signal clicked()

    width: Style.space(20)
    height: Style.space(20)
    radius: height / 2
    opacity: activeAction ? 1.0 : 0.35
    color: !activeAction ? "transparent"
      : ebMouse.containsMouse
        ? (danger ? Util.alpha(Commons.Color.urgent, 0.35) : Util.alpha(card.accentColor, 0.28))
        : Util.alpha(card.inkPrimary, card.isDark ? 0.12 : 0.10)
    border.width: 1
    border.color: Util.alpha(card.inkPrimary, 0.12)

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: eb.glyph
      color: eb.danger && ebMouse.containsMouse ? Commons.Color.urgent : card.inkPrimary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      id: ebMouse
      anchors.fill: parent
      enabled: eb.activeAction
      hoverEnabled: true
      cursorShape: eb.activeAction ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: eb.clicked()
    }
  }

  ColumnLayout {
    id: contentCol
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: card.contentPadding
    spacing: Style.space(6)

    RowLayout {
      id: editBar
      Layout.fillWidth: true
      spacing: Style.space(4)
      visible: card.editMode || cardHover.hovered || card.isDragging

      Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.space(20)

        RowLayout {
          anchors.fill: parent
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            text: "\u{F01DB}"
            color: card.isDragging ? card.accentColor : card.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Text {
            textFormat: Text.PlainText
            text: card.headerGlyph.length > 0 ? card.headerGlyph : "\u{F0570}"
            color: card.accentColor
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: card.widgetTitle
            color: card.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
          onPressed: (mouse) => {
            var pt = mapToItem(null, mouse.x, mouse.y)
            card.dragStarted(card.widgetId, pt.x, pt.y)
          }
          onPositionChanged: (mouse) => {
            if (!pressed) return
            var pt = mapToItem(null, mouse.x, mouse.y)
            card.dragMoved(card.widgetId, pt.x, pt.y)
          }
          onReleased: card.dragFinished(card.widgetId)
          onCanceled: card.dragFinished(card.widgetId)
        }
      }

      EditBtn {
        visible: card.editMode
        glyph: "\u{F005D}"
        activeAction: card.canMoveUp
        onClicked: card.moveUpRequested(card.widgetId)
      }
      EditBtn {
        visible: card.editMode
        glyph: "\u{F0045}"
        activeAction: card.canMoveDown
        onClicked: card.moveDownRequested(card.widgetId)
      }
      EditBtn {
        glyph: "\u{F0209}"
        danger: true
        onClicked: card.hideRequested(card.widgetId)
      }
    }

    ColumnLayout {
      id: bodyContainer
      Layout.fillWidth: true
      spacing: Style.space(6)
    }
  }

  // In Edit mode, allow dragging from anywhere on the card body
  MouseArea {
    anchors.fill: parent
    anchors.topMargin: editBar.implicitHeight + card.contentPadding
    visible: card.editMode
    hoverEnabled: true
    preventStealing: true
    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    onPressed: (mouse) => {
      var pt = mapToItem(null, mouse.x, mouse.y)
      card.dragStarted(card.widgetId, pt.x, pt.y)
    }
    onPositionChanged: (mouse) => {
      if (!pressed) return
      var pt = mapToItem(null, mouse.x, mouse.y)
      card.dragMoved(card.widgetId, pt.x, pt.y)
    }
    onReleased: card.dragFinished(card.widgetId)
    onCanceled: card.dragFinished(card.widgetId)
  }
}
