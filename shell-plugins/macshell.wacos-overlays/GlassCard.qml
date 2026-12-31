import QtQuick
import qs.Commons
import qs.Commons as Commons

// Tahoe/Sequoia liquid-glass surface container driven purely by Commons.Color.
// Adapts cleanly to both dark and light themes without hardcoding opaque colors.
Rectangle {
  id: card

  property real glassOpacity: 0.78
  property real radiusScale: 1.0
  property bool highlighted: false
  property bool hairline: true
  property color tintColor: Commons.Color.popups.background

  radius: Math.max(Style.space(8), Math.round(Style.cornerRadius * radiusScale))
  color: Qt.rgba(tintColor.r, tintColor.g, tintColor.b, glassOpacity)
  border.width: highlighted ? Math.max(1, Style.space(2)) : (hairline ? 1 : 0)
  border.color: highlighted
    ? Commons.Color.accent
    : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.14)

  // Subtle top specular highlight simulating liquid-glass edge refraction.
  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: Math.max(Style.space(8), Math.round(parent.radius * 0.95))
    anchors.rightMargin: Math.max(Style.space(8), Math.round(parent.radius * 0.95))
    anchors.topMargin: 1
    height: 1
    color: Qt.rgba(1, 1, 1, 0.22)
    visible: card.hairline
  }
}
