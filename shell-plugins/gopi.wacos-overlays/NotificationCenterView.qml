import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OverlayModel.js" as OverlayModel

Item {
  id: view

  property var strings: null
  property bool drawerOpen: false
  property bool dryRun: false
  property bool dndActive: false
  property var previewNotifications: null
  property var rawLiveText: "[]"
  property var rawHistoryText: "[]"
  property var expandedGroups: ({})
  property double nowSec: Date.now() / 1000

  readonly property string stateDir: (Quickshell.env("HOME") || "") + "/.local/state/omarchy/notifications"

  readonly property var currentDate: new Date()
  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property var calendarCells: OverlayModel.monthGrid(currentDate.getFullYear(), currentDate.getMonth())

  readonly property var notificationRows: {
    if (Array.isArray(previewNotifications)) return previewNotifications
    return OverlayModel.parseNotificationRows(rawLiveText, rawHistoryText)
  }
  readonly property var groupedNotifications: OverlayModel.groupNotifications(notificationRows)

  signal dismissRequested()

  function t(key) {
    return strings ? strings.t(key) : key
  }

  function tn(key, count) {
    return strings ? strings.tn(key, count) : String(count)
  }

  function fmt(tpl, val) {
    var s = String(tpl || "")
    return s.indexOf("%1") >= 0 ? s.arg(val) : s
  }

  function refreshData() {
    nowSec = Date.now() / 1000
    if (dryRun) return
    liveFile.reload()
    historyFile.reload()
    quietFile.reload()
  }

  function toggleDnd() {
    if (dryRun) {
      dndActive = !dndActive
      return
    }
    dndActive = !dndActive
    Quickshell.execDetached(["omarchy-shell", "notifications", "toggleDnd"])
  }

  function clearAll() {
    if (dryRun) {
      previewNotifications = []
      return
    }
    rawLiveText = "[]"
    Quickshell.execDetached(["omarchy-shell", "notifications", "dismissAll"])
  }

  function toggleGroup(groupKey) {
    var next = ({})
    for (var k in expandedGroups) next[k] = expandedGroups[k]
    next[groupKey] = !next[groupKey]
    expandedGroups = next
  }

  function formatRelTime(tsSec) {
    var spec = OverlayModel.relativeTimeSpec(tsSec, nowSec)
    if (spec.key === "nc.justNow") return t(spec.key)
    return fmt(t(spec.key), Commons.I18n.formatNumber(spec.value))
  }

  function handleKey(event) {
    if (event.key === Qt.Key_Escape) {
      dismissRequested()
      event.accepted = true
    }
  }

  // Only watch files while drawerOpen is true (zero idle cost).
  FileView {
    id: liveFile
    path: view.drawerOpen && !view.dryRun ? (view.stateDir + "/live.json") : ""
    watchChanges: view.drawerOpen && !view.dryRun
    printErrors: false
    onLoaded: view.rawLiveText = String(text() || "[]")
    onFileChanged: reload()
  }

  FileView {
    id: historyFile
    path: view.drawerOpen && !view.dryRun ? (view.stateDir + "/history.json") : ""
    watchChanges: view.drawerOpen && !view.dryRun
    printErrors: false
    onLoaded: view.rawHistoryText = String(text() || "[]")
    onFileChanged: reload()
  }

  FileView {
    id: quietFile
    path: view.drawerOpen && !view.dryRun ? (view.stateDir + "/quiet.json") : ""
    watchChanges: view.drawerOpen && !view.dryRun
    printErrors: false
    onLoaded: {
      var q = OverlayModel.parseJsonSafe(String(text() || ""), null)
      if (q && q.dnd !== undefined) view.dndActive = !!q.dnd
    }
    onFileChanged: reload()
  }

  // Click outside drawer to close
  MouseArea {
    anchors.fill: parent
    onClicked: view.dismissRequested()
  }

  GlassCard {
    id: drawer
    width: Math.min(Style.space(372), view.width - Style.space(24))
    height: view.height - Style.space(56)
    y: Style.space(42)
    x: LayoutMirroring.enabled
      ? (view.drawerOpen ? Style.space(14) : -width)
      : (view.drawerOpen ? view.width - width - Style.space(14) : view.width)
    glassOpacity: 0.84
    radiusScale: 1.5

    Behavior on x {
      NumberAnimation {
        duration: Style.duration(view.drawerOpen ? 180 : 120)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    MouseArea { anchors.fill: parent }

    Column {
      id: drawerCol
      anchors.fill: parent
      anchors.margins: Style.space(16)
      spacing: Style.space(14)

      // Header: Title + Date + Close
      Item {
        width: parent.width
        height: Style.space(40)

        Column {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            text: view.activeLocale.toString(view.currentDate, "dddd")
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }
          Text {
            textFormat: Text.PlainText
            text: view.activeLocale.toString(view.currentDate, "MMMM d, yyyy")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }
        }

        GlassCard {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(28)
          height: Style.space(28)
          radiusScale: 0.7
          glassOpacity: 0.55

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0156}"
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: view.dismissRequested()
          }
        }
      }

      // Quick Focus / DND + Clear All bar
      Row {
        width: parent.width
        spacing: Style.space(8)

        GlassCard {
          width: Math.floor((parent.width - Style.space(8)) * 0.6)
          height: Style.space(34)
          radiusScale: 0.9
          highlighted: view.dndActive
          glassOpacity: view.dndActive ? 0.85 : 0.52

          Row {
            anchors.centerIn: parent
            spacing: Style.space(6)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: view.dndActive ? "\u{F009B}" : "\u{F0594}"
              color: view.dndActive ? Commons.Color.accent : Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: view.dndActive ? view.t("nc.dndOn") : view.t("nc.dndOff")
              color: Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: view.toggleDnd()
          }
        }

        GlassCard {
          width: Math.floor((parent.width - Style.space(8)) * 0.4)
          height: Style.space(34)
          radiusScale: 0.9
          glassOpacity: view.notificationRows.length > 0 ? 0.62 : 0.35

          Row {
            anchors.centerIn: parent
            spacing: Style.space(5)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u{F05E9}"
              color: view.notificationRows.length > 0 ? Commons.Color.foreground : Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: view.t("nc.clearAll")
              color: view.notificationRows.length > 0 ? Commons.Color.foreground : Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          MouseArea {
            anchors.fill: parent
            enabled: view.notificationRows.length > 0
            cursorShape: Qt.PointingHandCursor
            onClicked: view.clearAll()
          }
        }
      }

      // Mini Calendar Summary Card
      GlassCard {
        width: parent.width
        height: calCol.implicitHeight + Style.space(20)
        glassOpacity: 0.54
        radiusScale: 1.0

        Column {
          id: calCol
          anchors.fill: parent
          anchors.margins: Style.space(10)
          spacing: Style.space(6)

          Row {
            width: parent.width
            Repeater {
              model: [0, 1, 2, 3, 4, 5, 6]
              delegate: Text {
                required property int modelData
                width: Math.floor(calCol.width / 7)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: view.activeLocale.dayName(modelData === 0 ? 7 : modelData, Locale.NarrowFormat)
                color: Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
                font.bold: true
              }
            }
          }

          Grid {
            width: parent.width
            columns: 7
            rowSpacing: Style.space(2)

            Repeater {
              model: view.calendarCells

              delegate: Item {
                required property var modelData
                width: Math.floor(calCol.width / 7)
                height: Style.space(22)
                readonly property bool isToday: modelData.inMonth && modelData.day === view.currentDate.getDate()

                Rectangle {
                  anchors.centerIn: parent
                  width: Style.space(22)
                  height: Style.space(22)
                  radius: width / 2
                  visible: isToday
                  color: Commons.Color.accent
                }

                Text {
                  anchors.centerIn: parent
                  visible: modelData.inMonth
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(modelData.day)
                  color: isToday ? Commons.Color.background : Commons.Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
                  font.bold: isToday
                }
              }
            }
          }
        }
      }

      // Section label
      Text {
        textFormat: Text.PlainText
        text: view.t("nc.title")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }

      // Grouped notifications list
      Item {
        width: parent.width
        height: Math.max(Style.space(100), drawerCol.height - Style.space(310))

        Column {
          anchors.centerIn: parent
          spacing: Style.space(6)
          visible: view.groupedNotifications.length === 0

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: "\u{F009A}"
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.display
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: view.t("nc.emptyTitle")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: view.t("nc.emptySubtitle")
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        ListView {
          anchors.fill: parent
          visible: view.groupedNotifications.length > 0
          clip: true
          spacing: Style.space(10)
          model: view.groupedNotifications

          delegate: GlassCard {
            required property var modelData
            readonly property bool isExpanded: !!view.expandedGroups[modelData.groupKey]
            readonly property var shownItems: isExpanded ? modelData.items : modelData.items.slice(0, 1)
            width: ListView.view ? ListView.view.width : drawerCol.width
            height: groupCol.implicitHeight + Style.space(22)
            radiusScale: 1.0
            glassOpacity: 0.66
            highlighted: modelData.urgency >= 2

            Column {
              id: groupCol
              anchors.fill: parent
              anchors.margins: Style.space(11)
              spacing: Style.space(6)

              // Group header
              Item {
                width: parent.width
                height: Style.space(20)

                Row {
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(6)

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: OverlayModel.iconGlyphForClass(modelData.app)
                    color: Commons.Color.accent
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: modelData.app
                    color: Commons.Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: modelData.items.length > 1
                    textFormat: Text.PlainText
                    text: "(" + Commons.I18n.formatNumber(modelData.items.length) + ")"
                    color: Commons.Color.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                  }
                }

                Text {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: view.formatRelTime(modelData.latestTs)
                  color: Commons.Color.muted
                  font.family: Style.font.family
                  font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
                }
              }

              Repeater {
                model: shownItems

                delegate: Column {
                  required property var modelData
                  width: groupCol.width
                  spacing: Style.space(2)

                  Text {
                    width: parent.width
                    visible: modelData.summary.length > 0
                    textFormat: Text.PlainText
                    text: modelData.summary
                    color: Commons.Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    visible: modelData.body.length > 0
                    textFormat: Text.PlainText
                    text: modelData.body
                    color: Commons.Color.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideRight
                  }
                }
              }

              Text {
                visible: modelData.items.length > 1
                textFormat: Text.PlainText
                text: isExpanded ? view.t("nc.showLess") : view.t("nc.showMore")
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: true

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: view.toggleGroup(modelData.groupKey)
                }
              }
            }
          }
        }
      }
    }
  }
}
