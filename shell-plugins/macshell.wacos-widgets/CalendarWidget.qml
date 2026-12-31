import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "WidgetsModel.js" as Model

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ calCellH: 21 })
  property var currentDate: new Date()

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int firstDayOfWeek: activeLocale.firstDayOfWeek
  readonly property int currentYear: currentDate.getFullYear()
  readonly property int currentMonth: currentDate.getMonth()
  readonly property int todayDay: currentDate.getDate()
  readonly property string monthYearText: currentDate.toLocaleString(activeLocale, "MMMM yyyy")
  readonly property string monthShortText: currentDate.toLocaleString(activeLocale, "MMM").toUpperCase()
  readonly property string weekdayShortText: currentDate.toLocaleString(activeLocale, "ddd").toUpperCase()
  readonly property var calendarCells: Model.buildCalendarCells(currentYear, currentMonth, firstDayOfWeek)

  readonly property var weekdayLabels: {
    var labels = []
    for (var i = 0; i < 7; i++) {
      var dayIdx = (firstDayOfWeek + i) % 7
      // 2024-01-07 is a Sunday
      var sample = new Date(2024, 0, 7 + dayIdx)
      labels.push(sample.toLocaleString(activeLocale, "ddd").slice(0, 1).toUpperCase())
    }
    return labels
  }

  implicitHeight: calRow.implicitHeight
  Layout.fillWidth: true

  RowLayout {
    id: calRow
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(10)

    // WacOS / iCal-inspired day badge sheet
    Rectangle {
      id: dayBadge
      Layout.preferredWidth: Style.space(66)
      Layout.preferredHeight: Style.space(78)
      Layout.alignment: Qt.AlignTop
      radius: Style.space(14)
      color: widget.isDark
        ? Util.alpha(Commons.Color.foreground, 0.08)
        : Qt.rgba(1, 1, 1, 0.85)
      border.width: 1
      border.color: Util.alpha(widget.inkPrimary, widget.isDark ? 0.16 : 0.12)

      Rectangle {
        id: badgeBand
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.space(22)
        topLeftRadius: dayBadge.radius
        topRightRadius: dayBadge.radius
        bottomLeftRadius: 0
        bottomRightRadius: 0
        color: widget.accentColor

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: widget.weekdayShortText
          color: Commons.Color.background
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
          font.letterSpacing: 0.8
        }
      }

      Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: badgeBand.bottom
        anchors.bottom: parent.bottom
        topPadding: Style.space(6)
        spacing: Style.space(0)

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(widget.todayDay)
          color: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.space(26)
          font.weight: Font.Bold
        }

        Text {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          textFormat: Text.PlainText
          text: widget.monthShortText
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.weight: Font.DemiBold
        }
      }
    }

    // Current month mini-grid
    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.space(4)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.monthYearText
        color: widget.inkPrimary
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 7
        columnSpacing: 0
        rowSpacing: Style.space(1)

        Repeater {
          model: widget.weekdayLabels
          Text {
            required property string modelData
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: modelData
            color: widget.inkSecondary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.weight: Font.Bold
          }
        }

        Repeater {
          model: widget.calendarCells
          Rectangle {
            id: dayCell
            required property int modelData
            readonly property bool isToday: modelData === widget.todayDay
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(widget.metrics.calCellH || 21)
            radius: height / 2
            color: dayCell.isToday ? widget.accentColor : "transparent"

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: dayCell.modelData > 0 ? Commons.I18n.formatNumber(dayCell.modelData) : ""
              color: dayCell.isToday ? Commons.Color.background : widget.inkPrimary
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: dayCell.isToday ? Font.Bold : Font.Normal
            }
          }
        }
      }
    }
  }
}
