import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ ringSize: 54 })
  property bool hasBattery: false
  property int batteryPercent: 0
  property string batteryStatus: ""
  property int cpuPercent: 0
  property int memoryPercent: 0
  property int diskPercent: 0

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property string batteryStatusLabel: {
    if (!strings) return ""
    if (!hasBattery) return strings.t("rings.ac")
    var st = batteryStatus.toLowerCase()
    if (st === "charging") return strings.t("rings.charging")
    if (st === "full") return strings.t("rings.full")
    if (st === "discharging") return strings.t("rings.discharging")
    return ""
  }

  readonly property bool isCharging: batteryStatus.toLowerCase() === "charging"
  readonly property color batteryColor: hasBattery && batteryPercent <= 20 && !isCharging
    ? Commons.Color.urgent
    : (isCharging ? Util.mix(accentColor, Commons.Color.foreground, 0.20) : accentColor)

  implicitHeight: mainCol.implicitHeight
  Layout.fillWidth: true

  component RingGauge: ColumnLayout {
    id: rg
    property real ratio: 0.0
    property string glyph: ""
    property string labelText: ""
    property string valueText: ""
    property color ringColor: widget.accentColor

    Layout.fillWidth: true
    spacing: Style.space(3)

    onRatioChanged: if (arcCanvas.available) arcCanvas.requestPaint()
    onRingColorChanged: if (arcCanvas.available) arcCanvas.requestPaint()

    Item {
      Layout.alignment: Qt.AlignHCenter
      Layout.preferredWidth: Style.space(widget.metrics.ringSize || 54)
      Layout.preferredHeight: Style.space(widget.metrics.ringSize || 54)

      Canvas {
        id: arcCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onAvailableChanged: if (available) requestPaint()

        onPaint: {
          var ctx = getContext("2d")
          var w = width
          var h = height
          if (w <= 0 || h <= 0) return
          ctx.clearRect(0, 0, w, h)

          var cx = w / 2
          var cy = h / 2
          var stroke = Math.max(4, Math.min(6, w * 0.095))
          var r = Math.min(w, h) / 2 - stroke / 2 - 1

          // Track ring
          ctx.beginPath()
          ctx.arc(cx, cy, r, 0, Math.PI * 2)
          ctx.lineWidth = stroke
          var ink = widget.inkPrimary
          ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, widget.isDark ? 0.14 : 0.12)
          ctx.stroke()

          // Value arc
          var clamped = Math.max(0, Math.min(1, rg.ratio))
          if (clamped > 0.005) {
            var start = -Math.PI / 2
            var end = start + clamped * Math.PI * 2
            ctx.beginPath()
            ctx.arc(cx, cy, r, start, end)
            ctx.lineWidth = stroke
            ctx.lineCap = "round"
            var c = rg.ringColor
            ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, 1.0)
            ctx.stroke()
          }
        }
      }

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: rg.glyph
        color: rg.ringColor
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
    }

    Text {
      Layout.alignment: Qt.AlignHCenter
      textFormat: Text.PlainText
      text: rg.valueText
      color: widget.inkPrimary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.weight: Font.Bold
    }

    Text {
      Layout.alignment: Qt.AlignHCenter
      textFormat: Text.PlainText
      text: rg.labelText
      color: widget.inkSecondary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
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
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.strings ? widget.strings.t("rings.title") : "Battery & System"
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        text: widget.batteryStatusLabel
        color: widget.batteryColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Medium
        visible: widget.batteryStatusLabel.length > 0
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      RingGauge {
        ratio: widget.hasBattery ? (widget.batteryPercent / 100.0) : 1.0
        glyph: widget.isCharging ? "\u{F0084}" : (widget.hasBattery ? "\u{F0079}" : "\u{F06A5}")
        labelText: widget.strings ? widget.strings.t("rings.battery") : "Bat"
        valueText: widget.hasBattery
          ? (Commons.I18n.formatNumber(widget.batteryPercent) + "%")
          : (widget.strings ? widget.strings.t("rings.ac") : "AC")
        ringColor: widget.batteryColor
      }

      RingGauge {
        ratio: widget.cpuPercent / 100.0
        glyph: "\u{F0EE0}"
        labelText: widget.strings ? widget.strings.t("rings.cpu") : "CPU"
        valueText: Commons.I18n.formatNumber(widget.cpuPercent) + "%"
        ringColor: widget.cpuPercent >= 85 ? Commons.Color.urgent : widget.accentColor
      }

      RingGauge {
        ratio: widget.memoryPercent / 100.0
        glyph: "\u{F035B}"
        labelText: widget.strings ? widget.strings.t("rings.ram") : "RAM"
        valueText: Commons.I18n.formatNumber(widget.memoryPercent) + "%"
        ringColor: widget.memoryPercent >= 85 ? Commons.Color.warning : Util.mix(widget.accentColor, Commons.Color.foreground, 0.25)
      }

      RingGauge {
        ratio: widget.diskPercent / 100.0
        glyph: "\u{F02CA}"
        labelText: widget.strings ? widget.strings.t("rings.disk") : "Disk"
        valueText: Commons.I18n.formatNumber(widget.diskPercent) + "%"
        ringColor: widget.diskPercent >= 90 ? Commons.Color.urgent : Util.mix(widget.accentColor, Commons.Color.muted, 0.30)
      }
    }
  }
}
