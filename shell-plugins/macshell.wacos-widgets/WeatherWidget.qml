import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "WidgetsModel.js" as Model

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var weatherData: null
  property bool weatherEnabled: false
  property bool weatherLoading: false
  property string weatherError: ""

  signal toggleWeatherEnabled()
  signal refreshWeatherRequested()

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property bool hasData: weatherData !== null && weatherData !== undefined
  readonly property string glyph: hasData
    ? Model.weatherGlyphForCode(weatherData.code, weatherData.isNight)
    : "\u{F0595}"
  readonly property string conditionLabel: {
    if (!hasData) return strings ? strings.t("weather.unavailable") : ""
    if (weatherData.condition && weatherData.condition.length > 0) return weatherData.condition
    return strings ? strings.t(Model.weatherKeyForCode(weatherData.code)) : ""
  }
  readonly property string cityLabel: {
    if (hasData && weatherData.city) return weatherData.city
    return strings ? strings.t("weather.defaultCity") : "Local"
  }

  implicitHeight: mainCol.implicitHeight
  Layout.fillWidth: true

  component IconBtn: Rectangle {
    id: ib
    property string iconGlyph: ""
    property bool busy: false
    signal clicked()

    width: Style.space(22)
    height: Style.space(22)
    radius: height / 2
    color: ibMouse.containsMouse
      ? Util.alpha(widget.accentColor, 0.25)
      : Util.alpha(widget.inkPrimary, widget.isDark ? 0.09 : 0.07)
    border.width: 1
    border.color: Util.alpha(widget.inkPrimary, 0.12)

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: ib.iconGlyph
      color: ibMouse.containsMouse ? widget.accentColor : widget.inkSecondary
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      id: ibMouse
      anchors.fill: parent
      enabled: !ib.busy
      hoverEnabled: true
      cursorShape: ib.busy ? Qt.ArrowCursor : Qt.PointingHandCursor
      onClicked: ib.clicked()
    }
  }

  ColumnLayout {
    id: mainCol
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(6)

    // Header row
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(5)

      Text {
        textFormat: Text.PlainText
        text: widget.hasData ? "\u{F034E}" : "\u{F0595}"
        color: widget.accentColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.hasData ? widget.cityLabel : (widget.strings ? widget.strings.t("weather.title") : "Weather")
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      Rectangle {
        visible: !widget.weatherEnabled && widget.hasData
        radius: height / 2
        color: Util.alpha(widget.inkPrimary, 0.12)
        implicitWidth: cachedTxt.implicitWidth + Style.space(10)
        implicitHeight: Style.space(16)

        Text {
          id: cachedTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: widget.strings ? widget.strings.t("weather.offlineCached") : "Cached"
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      IconBtn {
        visible: widget.weatherEnabled
        busy: widget.weatherLoading
        iconGlyph: "\u{F0450}"
        onClicked: widget.refreshWeatherRequested()
      }

      IconBtn {
        iconGlyph: widget.weatherEnabled ? "\u{F0208}" : "\u{F0209}"
        onClicked: widget.toggleWeatherEnabled()
      }
    }

    // Offline disclosure state (no cached data yet)
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)
      visible: !widget.hasData && !widget.weatherEnabled

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(8)

        Text {
          textFormat: Text.PlainText
          text: "\u{F0595}"
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.space(26)
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(2)

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: widget.strings ? widget.strings.t("weather.disabledTitle") : "Weather is offline"
            color: widget.inkPrimary
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
            elide: Text.ElideRight
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: widget.strings ? widget.strings.t("weather.disclosure") : ""
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Style.space(26)
        radius: Style.space(10)
        color: enMouse.containsMouse
          ? Util.alpha(widget.accentColor, 0.36)
          : Util.alpha(widget.accentColor, 0.22)
        border.width: 1
        border.color: Util.alpha(widget.accentColor, 0.45)

        Behavior on color {
          ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
        }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: widget.strings ? widget.strings.t("weather.enable") : "Enable live weather"
          color: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.DemiBold
        }

        MouseArea {
          id: enMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: widget.toggleWeatherEnabled()
        }
      }
    }

    // Loading / error when enabled with no cache
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)
      visible: !widget.hasData && widget.weatherEnabled

      Text {
        textFormat: Text.PlainText
        text: widget.weatherLoading ? "\u{F0450}" : "\u{F0591}"
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.space(22)
      }

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.weatherLoading
          ? (widget.strings ? widget.strings.t("weather.loading") : "Updating…")
          : (widget.weatherError.length > 0 ? widget.weatherError : (widget.strings ? widget.strings.t("weather.unavailable") : "Weather unavailable"))
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.Wrap
      }
    }

    // Live / cached weather content
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(10)
      visible: widget.hasData

      Text {
        textFormat: Text.PlainText
        text: widget.glyph
        color: widget.accentColor
        font.family: Style.font.family
        font.pixelSize: Style.space(34)
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)

        RowLayout {
          spacing: Style.space(6)
          Text {
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(widget.hasData ? widget.weatherData.tempC : 0) + "°"
            color: widget.inkPrimary
            font.family: Style.font.family
            font.pixelSize: Style.space(28)
            font.weight: Font.DemiBold
          }
          Text {
            Layout.alignment: Qt.AlignBaseline
            textFormat: Text.PlainText
            text: widget.conditionLabel
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.Medium
            elide: Text.ElideRight
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: widget.strings
              ? widget.strings.t("weather.highLow")
                  .arg(Commons.I18n.formatNumber(widget.hasData ? widget.weatherData.highC : 0) + "°")
                  .arg(Commons.I18n.formatNumber(widget.hasData ? widget.weatherData.lowC : 0) + "°")
              : ""
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Text {
            textFormat: Text.PlainText
            text: "\u{F059D} " + (widget.strings
              ? widget.strings.t("weather.wind").arg(Commons.I18n.formatNumber(widget.hasData ? widget.weatherData.windKmh : 0))
              : "")
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }

          Text {
            textFormat: Text.PlainText
            text: "\u{F058C} " + (widget.strings
              ? widget.strings.t("weather.humidity").arg(Commons.I18n.formatNumber(widget.hasData ? widget.weatherData.humidity : 0))
              : "")
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}
