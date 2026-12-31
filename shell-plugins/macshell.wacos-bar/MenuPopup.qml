import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons

// Reusable Tahoe/Sequoia liquid-glass dropdown menu anchored to a bar trigger.
PopupWindow {
  id: menu

  required property Item anchorItem
  property var hostBar: null
  property bool menuOpen: false
  property bool alignRight: false
  property int cardWidth: Style.space(248)
  property int topGap: Style.space(6)
  // Array of items:
  //   { kind: "separator" }
  //   { kind: "header", label: "..." }
  //   { label: "...", icon: "...", shortcut: "...", checked: false,
  //     itemDisabled: false, destructive: false, action: function() {} }
  property var items: []
  property string headerTitle: ""
  property string headerSubtitle: ""

  signal dismissRequested()
  signal actionTriggered(var item)

  readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
  readonly property bool isDarkSurface: Util.luminance(Commons.Color.background) < 0.5
  readonly property color glassFill: Util.alpha(
    Commons.Color.popups.background,
    menu.isDarkSurface ? 0.84 : 0.88
  )
  readonly property color glassBorder: Util.alpha(
    Commons.Color.popups.text,
    menu.isDarkSurface ? 0.16 : 0.14
  )
  readonly property color hoverFill: Util.alpha(
    Commons.Color.accent,
    menu.isDarkSurface ? 0.82 : 0.90
  )
  readonly property color hoverInk: Util.luminance(Commons.Color.accent) > 0.42
    ? "#111318"
    : "#ffffff"
  readonly property color primaryInk: Commons.Color.popups.text
  readonly property color mutedInk: Util.alpha(Commons.Color.popups.text, 0.58)
  readonly property color dangerInk: Commons.Color.urgent
  readonly property color specularTop: menu.isDarkSurface
    ? Qt.rgba(1.0, 1.0, 1.0, 0.12)
    : Qt.rgba(1.0, 1.0, 1.0, 0.45)

  property real reveal: menu.menuOpen ? 1.0 : 0.0
  Behavior on reveal {
    id: revealAnim
    NumberAnimation {
      duration: Style.duration(revealAnim.targetValue > 0 ? 180 : 120)
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  visible: menu.menuOpen || menu.reveal > 0.01
  color: "transparent"
  mask: Region { item: menu.menuOpen ? card : null }
  implicitWidth: menu.cardWidth
  implicitHeight: Math.max(Style.space(36), contentColumn.implicitHeight + Style.space(14))

  HyprlandFocusGrab {
    active: menu.menuOpen
    windows: menu.anchorWindow ? [menu, menu.anchorWindow] : [menu]
    onCleared: {
      if (menu.menuOpen) menu.dismissRequested()
    }
  }

  anchor {
    window: menu.anchorWindow
    adjustment: PopupAdjustment.Slide
    edges: Edges.Top | Edges.Left
    gravity: Edges.Bottom | Edges.Right
    rect.width: 1
    rect.height: 1

    onAnchoring: {
      var target = menu.anchorItem
      var win = menu.anchorWindow
      if (!target || !win) return
      var margin = Style.space(8)
      var localX = menu.alignRight ? (target.width - menu.implicitWidth) : 0
      var localY = target.height + menu.topGap
      var pt = win.contentItem.mapFromItem(target, localX, localY)
      var barH = menu.hostBar ? menu.hostBar.barSize : (pt.y)
      var clampedX = Math.max(margin, Math.min(pt.x, win.width - menu.implicitWidth - margin))
      var clampedY = Math.max(barH - Style.space(2), pt.y)
      // qmllint disable unresolved-type
      menu.anchor.rect.x = Math.round(clampedX)
      menu.anchor.rect.y = Math.round(clampedY)
      // qmllint enable unresolved-type
    }
  }

  Rectangle {
    id: card
    anchors.fill: parent
    radius: Math.max(Style.space(12), Style.cornerRadius)
    color: menu.glassFill
    border.width: 1
    border.color: menu.glassBorder
    opacity: menu.reveal
    scale: 0.97 + 0.03 * menu.reveal
    transformOrigin: menu.alignRight ? Item.TopRight : Item.TopLeft
    clip: true
    focus: menu.menuOpen

    LayoutMirroring.enabled: Commons.I18n.rightToLeft
    LayoutMirroring.childrenInherit: true

    Keys.onEscapePressed: menu.dismissRequested()

    // Subtle Tahoe specular rim highlight across top half
    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      gradient: Gradient {
        GradientStop { position: 0.0; color: menu.specularTop }
        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    ColumnLayout {
      id: contentColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(6)
      spacing: Style.space(2)

      // Optional header block
      ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Style.space(8)
        Layout.rightMargin: Style.space(8)
        Layout.topMargin: Style.space(4)
        Layout.bottomMargin: Style.space(2)
        spacing: Style.space(1)
        visible: menu.headerTitle.length > 0

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: menu.headerTitle
          color: menu.primaryInk
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }

        Text {
          Layout.fillWidth: true
          visible: menu.headerSubtitle.length > 0
          textFormat: Text.PlainText
          text: menu.headerSubtitle
          color: menu.mutedInk
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.Wrap
        }

        Rectangle {
          Layout.fillWidth: true
          Layout.topMargin: Style.space(5)
          Layout.preferredHeight: 1
          color: menu.glassBorder
        }
      }

      Repeater {
        model: menu.items

        delegate: Item {
          id: rowDelegate
          required property var modelData
          readonly property string rowKind: String(modelData.kind || "item")
          readonly property bool isSep: rowKind === "separator"
          readonly property bool isHeader: rowKind === "header"
          readonly property bool isDisabled: modelData.itemDisabled === true
          readonly property bool isDestructive: modelData.destructive === true
          readonly property bool isHovered: !isSep && !isHeader && !isDisabled && rowMouse.containsMouse

          Layout.fillWidth: true
          implicitHeight: isSep
            ? Style.space(9)
            : (isHeader ? Style.space(22) : Style.space(28))

          Rectangle {
            visible: rowDelegate.isSep
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(8)
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: menu.glassBorder
          }

          Text {
            visible: rowDelegate.isHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: String(rowDelegate.modelData.label || "")
            color: menu.mutedInk
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }

          Rectangle {
            visible: !rowDelegate.isSep && !rowDelegate.isHeader
            anchors.fill: parent
            radius: Style.space(7)
            color: rowDelegate.isHovered ? menu.hoverFill : "transparent"
            opacity: rowDelegate.isDisabled ? 0.45 : 1.0

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.space(9)
              anchors.rightMargin: Style.space(9)
              spacing: Style.space(8)

              Text {
                Layout.preferredWidth: Style.space(16)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: rowDelegate.modelData.checked === true
                  ? "\u{F012C}"
                  : String(rowDelegate.modelData.icon || "")
                color: rowDelegate.isHovered
                  ? menu.hoverInk
                  : (rowDelegate.isDestructive ? menu.dangerInk : menu.mutedInk)
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }

              Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: String(rowDelegate.modelData.label || "")
                color: rowDelegate.isHovered
                  ? menu.hoverInk
                  : (rowDelegate.isDestructive ? menu.dangerInk : menu.primaryInk)
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }

              Text {
                visible: String(rowDelegate.modelData.shortcut || "").length > 0
                textFormat: Text.PlainText
                text: String(rowDelegate.modelData.shortcut || "")
                color: rowDelegate.isHovered ? Util.alpha(menu.hoverInk, 0.85) : menu.mutedInk
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            MouseArea {
              id: rowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: rowDelegate.isDisabled ? Qt.ArrowCursor : Qt.PointingHandCursor
              onClicked: {
                if (rowDelegate.isDisabled) return
                var item = rowDelegate.modelData
                menu.dismissRequested()
                if (typeof item.action === "function") {
                  item.action()
                }
                menu.actionTriggered(item)
              }
            }
          }
        }
      }
    }
  }
}
