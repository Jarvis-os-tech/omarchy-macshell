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
  property bool spacesOnly: false
  property bool filterAllSpaces: false
  property bool dryRun: false
  property bool loadingData: false
  property int activeWorkspaceId: 1
  property var workspacesData: []
  property var allWindowsData: []
  property int nextWorkspaceId: 1
  property int selectedIndex: 0
  property int focusedSpaceId: -1

  readonly property var currentWorkspace: {
    var target = focusedSpaceId > 0 ? focusedSpaceId : activeWorkspaceId
    for (var i = 0; i < workspacesData.length; i++) {
      if (workspacesData[i].id === target) return workspacesData[i]
    }
    return workspacesData.length > 0 ? workspacesData[0] : null
  }

  readonly property var visibleWindows: {
    if (filterAllSpaces) return allWindowsData
    return currentWorkspace ? currentWorkspace.windows : []
  }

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
    if (dryRun) return
    loadingData = true
    if (!activeWsProc.running) activeWsProc.running = true
    if (!wsProc.running) wsProc.running = true
    if (!clientsProc.running) clientsProc.running = true
  }

  function applyHyprSnapshot(wsRaw, clientsRaw) {
    var wsParsed = OverlayModel.parseJsonSafe(wsRaw, [])
    var clParsed = OverlayModel.parseJsonSafe(clientsRaw, [])
    var built = OverlayModel.buildWorkspaceData(wsParsed, clParsed, activeWorkspaceId)
    workspacesData = built.workspaces
    allWindowsData = built.allWindows
    nextWorkspaceId = built.nextWorkspaceId
    if (focusedSpaceId <= 0) focusedSpaceId = activeWorkspaceId
    if (selectedIndex >= visibleWindows.length) selectedIndex = Math.max(0, visibleWindows.length - 1)
    loadingData = false
  }

  function switchToSpace(wsId) {
    if (dryRun) {
      activeWorkspaceId = wsId
      focusedSpaceId = wsId
      dismissRequested()
      return
    }
    if (!isFinite(Number(wsId))) return
    Quickshell.execDetached(["hyprctl", "dispatch", "workspace", String(Math.round(Number(wsId)))])
    dismissRequested()
  }

  function createNewSpace() {
    switchToSpace(nextWorkspaceId)
  }

  function focusWindow(win) {
    if (!win || !win.address) return
    if (dryRun) {
      dismissRequested()
      return
    }
    Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "address:" + String(win.address)])
    dismissRequested()
  }

  function closeWindow(win) {
    if (!win || !win.address) return
    if (dryRun) return
    Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + String(win.address)])
    var nextAll = []
    for (var i = 0; i < allWindowsData.length; i++) {
      if (allWindowsData[i].address !== win.address) nextAll.push(allWindowsData[i])
    }
    allWindowsData = nextAll
    var nextWs = []
    for (var j = 0; j < workspacesData.length; j++) {
      var ws = workspacesData[j]
      var wins = []
      for (var k = 0; k < ws.windows.length; k++) {
        if (ws.windows[k].address !== win.address) wins.push(ws.windows[k])
      }
      nextWs.push({
        id: ws.id, name: ws.name, monitor: ws.monitor,
        isSpecial: ws.isSpecial, active: ws.active, windows: wins
      })
    }
    workspacesData = nextWs
    if (selectedIndex >= visibleWindows.length) selectedIndex = Math.max(0, visibleWindows.length - 1)
  }

  function handleKey(event) {
    var key = Util.readingKey(event)
    if (key === Qt.Key_Escape) {
      dismissRequested()
      event.accepted = true
      return
    }
    if (key >= Qt.Key_1 && key <= Qt.Key_9) {
      var wsNum = key - Qt.Key_0
      switchToSpace(wsNum)
      event.accepted = true
      return
    }
    if (key === Qt.Key_Tab || key === Qt.Key_Right || key === Qt.Key_Down) {
      if (visibleWindows.length > 0) {
        selectedIndex = (selectedIndex + 1) % visibleWindows.length
      }
      event.accepted = true
      return
    }
    if (key === Qt.Key_Backtab || key === Qt.Key_Left || key === Qt.Key_Up) {
      if (visibleWindows.length > 0) {
        selectedIndex = (selectedIndex - 1 + visibleWindows.length) % visibleWindows.length
      }
      event.accepted = true
      return
    }
    if (key === Qt.Key_Return || key === Qt.Key_Enter) {
      if (visibleWindows.length > 0 && selectedIndex >= 0 && selectedIndex < visibleWindows.length) {
        focusWindow(visibleWindows[selectedIndex])
      }
      event.accepted = true
      return
    }
    if ((key === Qt.Key_W || key === Qt.Key_Delete) && visibleWindows.length > 0 && selectedIndex >= 0 && selectedIndex < visibleWindows.length) {
      closeWindow(visibleWindows[selectedIndex])
      event.accepted = true
      return
    }
  }

  property string _wsRaw: ""
  property string _clientsRaw: ""
  property int _doneCount: 0

  Process {
    id: activeWsProc
    command: ["hyprctl", "activeworkspace", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = OverlayModel.parseJsonSafe(String(text || ""), null)
        if (parsed && parsed.id !== undefined) {
          view.activeWorkspaceId = Number(parsed.id) || 1
          if (view.focusedSpaceId <= 0) view.focusedSpaceId = view.activeWorkspaceId
        }
      }
    }
  }

  Process {
    id: wsProc
    command: ["hyprctl", "workspaces", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        view._wsRaw = String(text || "")
        view._doneCount += 1
        if (view._doneCount >= 2) {
          view._doneCount = 0
          view.applyHyprSnapshot(view._wsRaw, view._clientsRaw)
        }
      }
    }
  }

  Process {
    id: clientsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        view._clientsRaw = String(text || "")
        view._doneCount += 1
        if (view._doneCount >= 2) {
          view._doneCount = 0
          view.applyHyprSnapshot(view._wsRaw, view._clientsRaw)
        }
      }
    }
  }

  // Click on empty background dismisses overlay.
  MouseArea {
    anchors.fill: parent
    onClicked: view.dismissRequested()
  }

  Column {
    anchors.fill: parent
    anchors.margins: Style.space(28)
    spacing: Style.space(20)

    // Header row with title + Space filter toggle
    Item {
      width: parent.width
      height: Style.space(38)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(12)

        Text {
          textFormat: Text.PlainText
          text: view.spacesOnly ? view.t("mc.spacesTitle") : view.t("mc.title")
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }

        GlassCard {
          radiusScale: 0.7
          height: Style.space(26)
          width: countLabel.implicitWidth + Style.space(18)
          glassOpacity: 0.55
          anchors.verticalCenter: parent.verticalCenter

          Text {
            id: countLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: view.fmt(view.tn("mc.windowCount", view.visibleWindows.length), Commons.I18n.formatNumber(view.visibleWindows.length))
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }
      }

      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        GlassCard {
          radiusScale: 0.8
          glassOpacity: view.filterAllSpaces ? 0.82 : 0.48
          highlighted: view.filterAllSpaces
          width: scopeBtnText.implicitWidth + Style.space(24)
          height: Style.space(30)

          Text {
            id: scopeBtnText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: view.filterAllSpaces ? view.t("mc.allSpaces") : view.t("mc.currentSpace")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              view.filterAllSpaces = !view.filterAllSpaces
              view.selectedIndex = 0
            }
          }
        }

        GlassCard {
          radiusScale: 0.8
          glassOpacity: closeAllMouse.containsMouse ? 0.85 : 0.5
          width: Style.space(30)
          height: Style.space(30)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0156}"
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: closeAllMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.dismissRequested()
          }
        }
      }
    }

    // Spaces strip (desktop thumbnails with live window wireframes)
    GlassCard {
      id: spacesStrip
      width: parent.width
      height: view.spacesOnly ? Style.space(200) : Style.space(126)
      glassOpacity: 0.52
      radiusScale: 1.4

      MouseArea { anchors.fill: parent }

      Flickable {
        anchors.fill: parent
        anchors.margins: Style.space(14)
        contentWidth: spacesRow.implicitWidth
        contentHeight: height
        clip: true
        flickableDirection: Flickable.HorizontalFlick

        Row {
          id: spacesRow
          height: parent.height
          spacing: Style.space(14)

          Repeater {
            model: view.workspacesData

            delegate: Column {
              id: wsDelegate
              required property var modelData
              readonly property int cardW: view.spacesOnly ? Style.space(230) : Style.space(148)
              readonly property int cardH: view.spacesOnly ? Style.space(138) : Style.space(76)
              spacing: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter

              GlassCard {
                width: wsDelegate.cardW
                height: wsDelegate.cardH
                radiusScale: 0.85
                highlighted: modelData.id === view.activeWorkspaceId || wsMouse.containsMouse
                glassOpacity: modelData.id === view.activeWorkspaceId ? 0.82 : 0.56

                // Mini window wireframe layout inside the space card
                Item {
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  clip: true

                  Repeater {
                    model: modelData.windows.slice(0, 6)

                    delegate: Rectangle {
                      required property var modelData
                      readonly property real screenW: view.width > 0 ? view.width : 1280
                      readonly property real screenH: view.height > 0 ? view.height : 720
                      x: Math.max(0, Math.min(parent.width - 14, (modelData.atX / screenW) * parent.width))
                      y: Math.max(0, Math.min(parent.height - 10, (modelData.atY / screenH) * parent.height))
                      width: Math.max(16, Math.min(parent.width - x, (modelData.sizeW / screenW) * parent.width))
                      height: Math.max(12, Math.min(parent.height - y, (modelData.sizeH / screenH) * parent.height))
                      radius: Style.space(3)
                      color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.28)
                      border.width: 1
                      border.color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.28)
                    }
                  }

                  Text {
                    anchors.centerIn: parent
                    visible: modelData.windows.length === 0
                    textFormat: Text.PlainText
                    text: modelData.isSpecial ? "\u{F0328}" : Commons.I18n.formatNumber(modelData.id)
                    color: Commons.Color.muted
                    font.family: Style.font.family
                    font.pixelSize: view.spacesOnly ? Style.font.display : Style.font.subtitle
                    font.bold: true
                  }
                }

                MouseArea {
                  id: wsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (view.spacesOnly || modelData.id !== view.focusedSpaceId) {
                      view.switchToSpace(modelData.id)
                    } else {
                      view.focusedSpaceId = modelData.id
                    }
                  }
                }
              }

              Text {
                width: wsDelegate.cardW
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: modelData.isSpecial
                  ? view.t("mc.specialSpace")
                  : view.fmt(view.t("mc.spaceLabel"), Commons.I18n.formatNumber(modelData.id))
                color: modelData.id === view.activeWorkspaceId ? Commons.Color.foreground : Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: modelData.id === view.activeWorkspaceId
                elide: Text.ElideRight
              }
            }
          }

          // New Space "+" button
          Column {
            spacing: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter

            GlassCard {
              width: view.spacesOnly ? Style.space(120) : Style.space(68)
              height: view.spacesOnly ? Style.space(138) : Style.space(76)
              radiusScale: 0.85
              glassOpacity: newSpaceMouse.containsMouse ? 0.78 : 0.42
              highlighted: newSpaceMouse.containsMouse

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u{F0415}"
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.display
              }

              MouseArea {
                id: newSpaceMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.createNewSpace()
              }
            }

            Text {
              width: view.spacesOnly ? Style.space(120) : Style.space(68)
              horizontalAlignment: Text.AlignHCenter
              textFormat: Text.PlainText
              text: view.t("mc.newSpace")
              color: Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
            }
          }
        }
      }
    }

    // Live grouped window grid
    Item {
      width: parent.width
      height: Math.max(Style.space(120), parent.height - spacesStrip.height - Style.space(104))

      Text {
        anchors.centerIn: parent
        visible: view.visibleWindows.length === 0
        textFormat: Text.PlainText
        text: view.loadingData
          ? view.t("mc.loading")
          : (view.filterAllSpaces ? view.t("mc.emptyAll") : view.t("mc.emptySpace"))
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
      }

      GridView {
        id: winGrid
        anchors.fill: parent
        visible: view.visibleWindows.length > 0
        clip: true
        readonly property int cols: Math.max(1, Math.min(4, Math.floor(width / Style.space(260))))
        cellWidth: Math.floor(width / cols)
        cellHeight: Style.space(168)
        model: view.visibleWindows

        delegate: Item {
          required property var modelData
          required property int index
          width: winGrid.cellWidth
          height: winGrid.cellHeight

          GlassCard {
            id: winCard
            anchors.fill: parent
            anchors.margins: Style.space(10)
            radiusScale: 1.2
            glassOpacity: index === view.selectedIndex ? 0.86 : 0.68
            highlighted: index === view.selectedIndex || winMouse.containsMouse

            scale: winMouse.containsMouse ? 1.015 : 1.0
            Behavior on scale {
              NumberAnimation {
                duration: Style.duration(140)
                easing.type: Easing.Bezier
                easing.bezierCurve: Style.easeOut
              }
            }

            MouseArea {
              id: winMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: view.selectedIndex = index
              onClicked: view.focusWindow(modelData)
            }

            // Close button (top-right)
            Rectangle {
              id: closeWinBtn
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.margins: Style.space(10)
              width: Style.space(24)
              height: Style.space(24)
              radius: width / 2
              visible: winMouse.containsMouse || index === view.selectedIndex
              color: closeWinMouse.containsMouse
                ? Commons.Color.urgent
                : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.16)
              z: 2

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "\u{F0156}"
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: closeWinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.closeWindow(modelData)
              }
            }

            Column {
              anchors.fill: parent
              anchors.margins: Style.space(16)
              spacing: Style.space(10)

              // App badge
              Row {
                width: parent.width - Style.space(28)
                spacing: Style.space(10)

                Rectangle {
                  width: Style.space(38)
                  height: Style.space(38)
                  radius: Style.space(10)
                  color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.22)

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: OverlayModel.iconGlyphForClass(modelData.appClass)
                    color: Commons.Color.accent
                    font.family: Style.font.family
                    font.pixelSize: Style.font.title
                  }
                }

                Column {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width - Style.space(48)
                  spacing: Style.space(2)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: modelData.appClass || "App"
                    color: Commons.Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: view.fmt(view.t("mc.spaceLabel"), Commons.I18n.formatNumber(modelData.workspaceId))
                    color: Commons.Color.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                  }
                }
              }

              // Title preview line
              Rectangle {
                width: parent.width
                height: Style.space(52)
                radius: Style.space(8)
                color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, 0.42)
                border.width: 1
                border.color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.08)

                Text {
                  anchors.fill: parent
                  anchors.margins: Style.space(10)
                  textFormat: Text.PlainText
                  text: modelData.title
                  color: Commons.Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                  maximumLineCount: 2
                  elide: Text.ElideRight
                  verticalAlignment: Text.AlignVCenter
                }
              }
            }
          }
        }
      }
    }

    // Bottom hint
    Text {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: view.t("mc.hint")
      color: Commons.Color.muted
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }
}
