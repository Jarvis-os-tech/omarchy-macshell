import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ clockDial: 92, clockDigitalPx: 36 })
  property var currentDate: new Date()
  property string clockMode: "analog"

  signal toggleClockMode()

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int hour24: currentDate.getHours()
  readonly property int hour12: (hour24 % 12) === 0 ? 12 : (hour24 % 12)
  readonly property string minuteStr: {
    var m = currentDate.getMinutes()
    return m < 10 ? ("0" + m) : String(m)
  }
  readonly property string timeText: hour12 + ":" + minuteStr
  readonly property string ampmText: hour24 >= 12 ? "PM" : "AM"
  readonly property string secondsText: {
    var s = currentDate.getSeconds()
    return s < 10 ? ("0" + s) : String(s)
  }
  readonly property string dayNameText: currentDate.toLocaleString(activeLocale, "dddd")
  readonly property string dateLongText: currentDate.toLocaleString(activeLocale, "MMMM d")
  readonly property string yearText: currentDate.toLocaleString(activeLocale, "yyyy")
  readonly property bool isAnalog: clockMode === "analog"

  implicitHeight: isAnalog ? analogRow.implicitHeight : digitalCol.implicitHeight
  Layout.fillWidth: true

  onCurrentDateChanged: {
    if (widget.isAnalog && dialCanvas.available) dialCanvas.requestPaint()
  }
  onClockModeChanged: {
    if (widget.isAnalog && dialCanvas.available) dialCanvas.requestPaint()
  }
  onIsDarkChanged: {
    if (widget.isAnalog && dialCanvas.available) dialCanvas.requestPaint()
  }
  onAccentColorChanged: {
    if (widget.isAnalog && dialCanvas.available) dialCanvas.requestPaint()
  }

  component ModePill: Rectangle {
    id: pill
    width: Style.space(22)
    height: Style.space(22)
    radius: height / 2
    color: pillMouse.containsMouse
      ? Util.alpha(widget.accentColor, 0.25)
      : Util.alpha(widget.inkPrimary, widget.isDark ? 0.10 : 0.08)
    border.width: 1
    border.color: Util.alpha(widget.inkPrimary, 0.12)

    Behavior on color {
      ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
    }

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: widget.isAnalog ? "\u{F0150}" : "\u{F056E}"
      color: pillMouse.containsMouse ? widget.accentColor : widget.inkSecondary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      id: pillMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: widget.toggleClockMode()
    }
  }

  // Analog macOS Sonoma/Sequoia dial
  RowLayout {
    id: analogRow
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(12)
    visible: widget.isAnalog

    Canvas {
      id: dialCanvas
      Layout.preferredWidth: Style.space(widget.metrics.clockDial || 92)
      Layout.preferredHeight: Style.space(widget.metrics.clockDial || 92)
      Layout.alignment: Qt.AlignVCenter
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
        var r = Math.min(w, h) / 2 - 2

        // Translucent frosted dial disc
        ctx.beginPath()
        ctx.arc(cx, cy, r, 0, Math.PI * 2)
        ctx.fillStyle = widget.isDark
          ? "rgba(255, 255, 255, 0.08)"
          : "rgba(255, 255, 255, 0.72)"
        ctx.fill()
        ctx.lineWidth = 1.25
        ctx.strokeStyle = widget.isDark
          ? "rgba(255, 255, 255, 0.22)"
          : "rgba(0, 0, 0, 0.14)"
        ctx.stroke()

        // Hour ticks (cardinal ticks stronger)
        for (var i = 0; i < 12; i++) {
          var ang = (i * Math.PI) / 6
          var isCardinal = (i % 3 === 0)
          var rOuter = r * 0.88
          var rInner = r * (isCardinal ? 0.72 : 0.80)
          ctx.beginPath()
          ctx.moveTo(cx + Math.sin(ang) * rInner, cy - Math.cos(ang) * rInner)
          ctx.lineTo(cx + Math.sin(ang) * rOuter, cy - Math.cos(ang) * rOuter)
          ctx.lineWidth = isCardinal ? 2.0 : 1.1
          ctx.lineCap = "round"
          var tickCol = widget.inkPrimary
          ctx.strokeStyle = Qt.rgba(tickCol.r, tickCol.g, tickCol.b, isCardinal ? 0.88 : 0.42)
          ctx.stroke()
        }

        var d = widget.currentDate
        var sec = d.getSeconds()
        var min = d.getMinutes() + sec / 60
        var hr = (d.getHours() % 12) + min / 60

        // Hour hand
        var hAng = (hr * Math.PI) / 6
        ctx.beginPath()
        ctx.moveTo(cx - Math.sin(hAng) * (r * 0.08), cy + Math.cos(hAng) * (r * 0.08))
        ctx.lineTo(cx + Math.sin(hAng) * (r * 0.48), cy - Math.cos(hAng) * (r * 0.48))
        ctx.lineWidth = 3.2
        ctx.lineCap = "round"
        var pCol = widget.inkPrimary
        ctx.strokeStyle = Qt.rgba(pCol.r, pCol.g, pCol.b, 0.95)
        ctx.stroke()

        // Minute hand
        var mAng = (min * Math.PI) / 30
        ctx.beginPath()
        ctx.moveTo(cx - Math.sin(mAng) * (r * 0.10), cy + Math.cos(mAng) * (r * 0.10))
        ctx.lineTo(cx + Math.sin(mAng) * (r * 0.69), cy - Math.cos(mAng) * (r * 0.69))
        ctx.lineWidth = 2.1
        ctx.lineCap = "round"
        ctx.strokeStyle = Qt.rgba(pCol.r, pCol.g, pCol.b, 0.92)
        ctx.stroke()

        // Second hand in accent color
        var sAng = (sec * Math.PI) / 30
        var aCol = widget.accentColor
        ctx.beginPath()
        ctx.moveTo(cx - Math.sin(sAng) * (r * 0.18), cy + Math.cos(sAng) * (r * 0.18))
        ctx.lineTo(cx + Math.sin(sAng) * (r * 0.78), cy - Math.cos(sAng) * (r * 0.78))
        ctx.lineWidth = 1.25
        ctx.lineCap = "round"
        ctx.strokeStyle = Qt.rgba(aCol.r, aCol.g, aCol.b, 1.0)
        ctx.stroke()

        // Center pin
        ctx.beginPath()
        ctx.arc(cx, cy, 3.0, 0, Math.PI * 2)
        ctx.fillStyle = Qt.rgba(aCol.r, aCol.g, aCol.b, 1.0)
        ctx.fill()

        ctx.beginPath()
        ctx.arc(cx, cy, 1.3, 0, Math.PI * 2)
        ctx.fillStyle = widget.isDark ? "#0d1218" : "#ffffff"
        ctx.fill()
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      spacing: Style.space(2)

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: widget.dayNameText.toUpperCase()
          color: widget.accentColor
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 1.0
          elide: Text.ElideRight
        }

        ModePill {}
      }

      RowLayout {
        spacing: Style.space(4)

        Text {
          textFormat: Text.PlainText
          text: widget.timeText
          color: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.space(Math.round((widget.metrics.clockDigitalPx || 36) * 0.72))
          font.weight: Font.DemiBold
        }

        Text {
          Layout.alignment: Qt.AlignBaseline
          textFormat: Text.PlainText
          text: widget.ampmText
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.Medium
        }
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.dateLongText
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.Medium
        elide: Text.ElideRight
      }

      Text {
        textFormat: Text.PlainText
        text: widget.yearText + " · :" + widget.secondsText
        color: Util.alpha(widget.inkSecondary, 0.8)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }

  // Digital tabular clock
  ColumnLayout {
    id: digitalCol
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(2)
    visible: !widget.isAnalog

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.dayNameText.toUpperCase()
        color: widget.accentColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        font.letterSpacing: 1.2
        elide: Text.ElideRight
      }

      ModePill {}
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(5)

      Text {
        textFormat: Text.PlainText
        text: widget.timeText
        color: widget.inkPrimary
        font.family: Style.font.family
        font.pixelSize: Style.space(widget.metrics.clockDigitalPx || 36)
        font.weight: Font.DemiBold
      }

      Text {
        Layout.alignment: Qt.AlignBaseline
        textFormat: Text.PlainText
        text: widget.ampmText
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.weight: Font.Medium
      }

      Item { Layout.fillWidth: true }

      Text {
        Layout.alignment: Qt.AlignBaseline
        textFormat: Text.PlainText
        text: widget.dateLongText
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.Medium
      }
    }
  }
}
