import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "LaunchpadModel.js" as Model

// Full-screen translucent frosted/liquid-glass Launchpad overlay inspired by
// macOS Sequoia/Tahoe and WacOS launchpad.rs. Uses layer-shell with brief
// Exclusive focus priming followed by OnDemand, matching KeyboardPanel.qml.
Panel {
  id: root
  moduleName: "macshell.wacos-launchpad"
  ipcTarget: "macshell.wacos-launchpad"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  // Launchpad state (zero property-name collisions with Item properties).
  property string queryText: ""
  property string selectedCategory: "all"
  property int currentPage: 0
  property int selectedIndex: 0
  property bool editMode: false
  property var infoApp: null
  property var filteredApps: []
  property var categoryCounts: ({
    all: 0, productivity: 0, internet: 0, media: 0, system: 0, dev: 0, utilities: 0
  })
  property var pinnedIds: []
  property string toastMessage: ""
  property real pageSlideOffset: 0
  property int wheelAccumulator: 0
  property bool focusPrimed: false

  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string shellConfigPath: homeDir ? (homeDir + "/.config/omarchy/shell.json") : ""
  readonly property string wallpaperPath: homeDir ? (homeDir + "/.local/state/omarchy/current/background") : ""

  readonly property bool isDarkTheme: Util.luminance(Commons.Color.background) < 0.45
  readonly property color baseText: isDarkTheme ? "#f5f7fa" : "#11161f"
  readonly property color mutedText: Util.alpha(baseText, isDarkTheme ? 0.68 : 0.62)
  readonly property color accentColor: Commons.Color.accent
  readonly property color onAccentText: Util.luminance(accentColor) > 0.45 ? "#0b1118" : "#ffffff"
  readonly property color glassSurface: isDarkTheme
    ? Util.alpha("#181e2c", 0.56)
    : Util.alpha("#ffffff", 0.64)
  readonly property color glassSurfaceStrong: isDarkTheme
    ? Util.alpha("#171d2b", 0.94)
    : Util.alpha("#f7f9fc", 0.95)
  readonly property color glassPillFill: isDarkTheme
    ? Util.alpha("#ffffff", 0.10)
    : Util.alpha("#0f172a", 0.08)
  readonly property color glassPillHover: isDarkTheme
    ? Util.alpha("#ffffff", 0.18)
    : Util.alpha("#0f172a", 0.14)
  readonly property color glassBorder: isDarkTheme
    ? Util.alpha("#ffffff", 0.20)
    : Util.alpha("#0f172a", 0.14)
  readonly property color glassHairlineTop: isDarkTheme
    ? Util.alpha("#ffffff", 0.30)
    : Util.alpha("#ffffff", 0.82)
  readonly property color scrimTint: isDarkTheme
    ? Util.alpha(Commons.Color.background, 0.44)
    : Util.alpha(Commons.Color.background, 0.50)
  readonly property color shadowTint: Util.alpha("#000000", isDarkTheme ? 0.52 : 0.24)

  readonly property int motionInMs: Style.duration(200)
  readonly property int motionOutMs: Style.duration(140)
  readonly property int motionQuickMs: Style.duration(150)
  readonly property int motionPageMs: Style.duration(180)

  readonly property real overlayWidth: overlayWindow.screenW > 0 ? overlayWindow.screenW : 1280
  readonly property real overlayHeight: overlayWindow.screenH > 0 ? overlayWindow.screenH : 720
  readonly property real horizontalGutter: Math.max(Style.space(28), Math.min(Style.space(72), overlayWidth * 0.045))
  readonly property real topChromeHeight: Style.space(114)
  readonly property real bottomChromeHeight: Style.space(82)
  readonly property var gridMetrics: Model.computeGridMetrics(
    Math.max(360, overlayWidth - horizontalGutter * 2),
    Math.max(260, overlayHeight - topChromeHeight - bottomChromeHeight)
  )
  readonly property int gridColumns: gridMetrics.columns
  readonly property int gridRows: gridMetrics.rows
  readonly property int pageSize: gridMetrics.pageSize
  readonly property int cellWidth: gridMetrics.cellWidth
  readonly property int cellHeight: gridMetrics.cellHeight
  readonly property int iconSize: gridMetrics.iconSize

  readonly property int pageCount: Math.max(1, Math.ceil(filteredApps.length / pageSize))
  readonly property var pageApps: {
    var start = currentPage * pageSize
    return filteredApps.slice(start, start + pageSize)
  }

  onGridMetricsChanged: clampSelectionAndPage()

  function resolveIcon(iconName, desktopId) {
    var candidates = Model.iconCandidates(iconName, desktopId)
    for (var i = 0; i < candidates.length; i++) {
      var candidate = candidates[i]
      if (!candidate) continue
      if (candidate.indexOf("file://") === 0 || candidate.indexOf("image://") === 0) return candidate
      if (candidate.charAt(0) === "/") return Util.fileUrl(candidate)
      var found = Quickshell.iconPath(candidate, true)
      if (found) return found
    }
    return ""
  }

  function rebuildApps() {
    var entries = DesktopEntries.applications ? (DesktopEntries.applications.values || []) : []
    var result = Model.filterAndSort(
      entries,
      root.queryText,
      root.selectedCategory,
      root.pinnedIds,
      root.resolveIcon
    )
    root.filteredApps = result.items
    root.categoryCounts = result.counts
    clampSelectionAndPage()
  }

  function clampSelectionAndPage() {
    var totalPages = Math.max(1, Math.ceil(root.filteredApps.length / root.pageSize))
    if (root.currentPage >= totalPages) root.currentPage = totalPages - 1
    if (root.currentPage < 0) root.currentPage = 0
    var onPage = Math.max(0, root.filteredApps.length - root.currentPage * root.pageSize)
    var visibleCount = Math.min(root.pageSize, onPage)
    if (visibleCount <= 0) root.selectedIndex = 0
    else if (root.selectedIndex >= visibleCount) root.selectedIndex = visibleCount - 1
    else if (root.selectedIndex < 0) root.selectedIndex = 0
  }

  function open() {
    queryText = ""
    selectedCategory = "all"
    currentPage = 0
    selectedIndex = 0
    editMode = false
    infoApp = null
    toastMessage = ""
    wheelAccumulator = 0
    pageSlideOffset = 0
    if (shellConfigFile.path) shellConfigFile.reload()
    rebuildApps()
    root.controller.show()
    Qt.callLater(focusSearchField)
  }

  function close() {
    infoApp = null
    editMode = false
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function focusSearchField() {
    if (searchInput && root.opened) {
      if (searchInput.text !== root.queryText) searchInput.text = root.queryText
      searchInput.forceActiveFocus()
    }
  }

  function setCategory(categoryId) {
    if (categoryId === root.selectedCategory) return
    root.selectedCategory = categoryId
    root.currentPage = 0
    root.selectedIndex = 0
    root.infoApp = null
    root.rebuildApps()
  }

  function cycleCategory(delta) {
    var cats = Model.CATEGORIES
    var idx = 0
    for (var i = 0; i < cats.length; i++) {
      if (cats[i].id === root.selectedCategory) { idx = i; break }
    }
    var next = (idx + delta + cats.length) % cats.length
    setCategory(cats[next].id)
  }

  function setPage(index, animate) {
    var clamped = Math.max(0, Math.min(index, root.pageCount - 1))
    if (clamped === root.currentPage) return
    var direction = clamped > root.currentPage ? 1 : -1
    root.currentPage = clamped
    root.selectedIndex = 0
    root.clampSelectionAndPage()
    if (animate !== false && root.motionPageMs > 0) {
      pageSlideAnim.stop()
      root.pageSlideOffset = direction * Style.space(28)
      pageSlideAnim.start()
    } else {
      root.pageSlideOffset = 0
    }
  }

  function moveSelection(deltaCol, deltaRow) {
    var count = root.pageApps.length
    if (count === 0) return

    var cols = root.gridColumns
    var idx = root.selectedIndex
    var row = Math.floor(idx / cols)
    var col = idx % cols

    if (deltaCol !== 0) {
      var target = idx + deltaCol
      if (target < 0) {
        if (root.currentPage > 0) {
          root.setPage(root.currentPage - 1)
          root.selectedIndex = Math.max(0, root.pageApps.length - 1)
        }
        return
      }
      if (target >= count) {
        if (root.currentPage < root.pageCount - 1) {
          root.setPage(root.currentPage + 1)
          root.selectedIndex = 0
        }
        return
      }
      root.selectedIndex = target
      return
    }

    if (deltaRow !== 0) {
      var nextRowIdx = (row + deltaRow) * cols + col
      if (nextRowIdx >= 0 && nextRowIdx < count) {
        root.selectedIndex = nextRowIdx
      } else if (deltaRow > 0 && row * cols + cols < count) {
        root.selectedIndex = count - 1
      }
    }
  }

  function launchApp(item) {
    if (!item || !item.desktopId) return
    var entry = DesktopEntries.byId(item.desktopId)
    if (entry && typeof entry.execute === "function") {
      entry.execute()
    } else {
      var launchId = item.desktopId.slice(-8) === ".desktop"
        ? item.desktopId
        : item.desktopId + ".desktop"
      Util.execArgv(["gtk-launch", launchId])
    }
    root.close()
  }

  function togglePinToDock(item) {
    if (!item || !item.normalizedId) return
    var key = item.normalizedId
    var currentlyPinned = root.pinnedIds.indexOf(key) >= 0
    Util.execArgv(["omarchy-dock", currentlyPinned ? "unpin" : "pin", key])

    var next = root.pinnedIds.slice()
    if (currentlyPinned) {
      next = next.filter(function(id) { return id !== key })
      showToast(strings.t("toast.unpinned").arg(item.title))
    } else {
      next.push(key)
      showToast(strings.t("toast.pinned").arg(item.title))
    }
    root.pinnedIds = next

    if (root.infoApp && root.infoApp.normalizedId === key) {
      var updated = Object.assign({}, root.infoApp)
      updated.isPinned = !currentlyPinned
      root.infoApp = updated
    }
    root.rebuildApps()
  }

  function copyDesktopId(item) {
    if (!item || !item.normalizedId) return
    Util.execArgv(["wl-copy", item.normalizedId])
    showToast(strings.t("toast.copied").arg(item.normalizedId))
  }

  function showToast(text) {
    root.toastMessage = String(text || "")
    if (root.toastMessage) toastTimer.restart()
  }

  function pageIndexes() {
    var list = []
    for (var i = 0; i < root.pageCount; i++) list.push(i)
    return list
  }

  function handleEscape() {
    if (root.infoApp) {
      root.infoApp = null
      Qt.callLater(focusSearchField)
    } else if (root.editMode) {
      root.editMode = false
      Qt.callLater(focusSearchField)
    } else if (root.queryText.length > 0) {
      searchInput.text = ""
      root.queryText = ""
      root.currentPage = 0
      root.selectedIndex = 0
      root.rebuildApps()
    } else {
      root.close()
    }
  }

  function handleKeyEvent(event) {
    if (event.key === Qt.Key_Escape) {
      root.handleEscape()
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      var step = (event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)) ? -1 : 1
      root.cycleCategory(step)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_PageUp) {
      root.setPage(root.currentPage - 1)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_PageDown) {
      root.setPage(root.currentPage + 1)
      event.accepted = true
      return
    }
    if (root.infoApp) {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        root.launchApp(root.infoApp)
        event.accepted = true
      }
      return
    }
    var dirKey = Util.readingKey(event)
    if (event.key === Qt.Key_Up) {
      root.moveSelection(0, -1)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Down) {
      root.moveSelection(0, 1)
      event.accepted = true
      return
    }
    if (dirKey === Qt.Key_Left) {
      if (!searchInput.activeFocus || searchInput.text.length === 0 || searchInput.cursorPosition === 0) {
        root.moveSelection(-1, 0)
        event.accepted = true
      }
      return
    }
    if (dirKey === Qt.Key_Right) {
      if (!searchInput.activeFocus || searchInput.text.length === 0 || searchInput.cursorPosition === searchInput.text.length) {
        root.moveSelection(1, 0)
        event.accepted = true
      }
      return
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (root.pageApps.length > 0) {
        var targetIdx = Math.max(0, Math.min(root.selectedIndex, root.pageApps.length - 1))
        var chosen = root.pageApps[targetIdx]
        if (root.editMode) root.infoApp = chosen
        else root.launchApp(chosen)
      }
      event.accepted = true
    }
  }

  onOpenedChanged: {
    if (hostWidget && "popupOpen" in hostWidget && hostWidget.popupOpen !== opened) {
      hostWidget.popupOpen = opened
    }
    if (opened) {
      focusPrimed = false
      if (overlayWindow.backingWindowVisible) focusPrimeTimer.restart()
      if (bar) bar.requestPopout(barIdentity)
      if (shellConfigFile.path) shellConfigFile.reload()
      rebuildApps()
      Qt.callLater(focusSearchField)
    } else {
      focusPrimeTimer.stop()
      refreshDebounceTimer.stop()
      focusPrimed = false
      if (bar && bar.activePopout === barIdentity) bar.releasePopout(barIdentity)
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Loaded on-demand when Launchpad opens; watchChanges is false so zero idle cost.
  FileView {
    id: shellConfigFile
    path: root.shellConfigPath
    watchChanges: false
    printErrors: false
    onLoaded: {
      try {
        var cfg = JSON.parse(text())
        var rawPinned = cfg && cfg.dock && Array.isArray(cfg.dock.pinned) ? cfg.dock.pinned : []
        var clean = []
        for (var i = 0; i < rawPinned.length; i++) {
          var id = Model.normalizeDesktopId(rawPinned[i])
          if (id && clean.indexOf(id) < 0) clean.push(id)
        }
        root.pinnedIds = clean
        if (root.opened) root.rebuildApps()
      } catch (e) {
      }
    }
  }

  // Keep app list fresh if DesktopEntries finishes indexing after open or on install/remove.
  // Coalesced with a 60ms one-shot timer (not repeating) to avoid rebuilding per entry.
  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() {
      if (root.opened) refreshDebounceTimer.restart()
    }
  }

  Timer {
    id: refreshDebounceTimer
    interval: 60
    repeat: false
    onTriggered: if (root.opened) root.rebuildApps()
  }

  Timer {
    id: focusPrimeTimer
    interval: 75
    repeat: false
    onTriggered: if (root.opened) root.focusPrimed = true
  }

  Timer {
    id: toastTimer
    interval: 1900
    repeat: false
    onTriggered: root.toastMessage = ""
  }

  NumberAnimation {
    id: pageSlideAnim
    target: root
    property: "pageSlideOffset"
    to: 0
    duration: root.motionPageMs
    easing.type: Easing.Bezier
    easing.bezierCurve: Style.easeOut
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: root.baseText
    elide: Text.ElideRight
  }

  PanelWindow {
    id: overlayWindow

    readonly property var anchorWindow: root.anchorItem ? root.anchorItem.QsWindow.window : null
    readonly property real screenW: screen ? screen.width : 0
    readonly property real screenH: screen ? screen.height : 0

    screen: anchorWindow ? anchorWindow.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: root.opened || stageShell.revealProgress > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    // Registered in Hyprland window-glassy.lua for compositor blur and no_anim.
    WlrLayershell.namespace: "omarchy-keyboard-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened
      ? (root.focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
      : WlrKeyboardFocus.None

    onBackingWindowVisibleChanged: {
      if (root.opened && backingWindowVisible) focusPrimeTimer.restart()
    }

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Multi-monitor dismissal twins (matches KeyboardPanel.qml).
    Variants {
      model: root.opened ? Quickshell.screens : []

      delegate: Component {
        PanelWindow {
          required property var modelData
          screen: modelData
          visible: root.opened && !!overlayWindow.screen && modelData.name !== overlayWindow.screen.name
          color: "transparent"
          exclusionMode: ExclusionMode.Ignore
          WlrLayershell.namespace: "omarchy-keyboard-panel-dismiss"
          WlrLayershell.layer: WlrLayer.Overlay
          WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
          anchors { top: true; bottom: true; left: true; right: true }
          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.close()
          }
        }
      }
    }

    Item {
      id: stageShell
      anchors.fill: parent
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true

      property real revealProgress: root.opened ? 1 : 0
      Behavior on revealProgress {
        id: revealBehavior
        NumberAnimation {
          duration: revealBehavior.targetValue > 0 ? root.motionInMs : root.motionOutMs
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      opacity: revealProgress

      // Blurred wallpaper backing loaded only while visible (zero idle memory/CPU).
      Loader {
        id: backdropLoader
        anchors.fill: parent
        active: overlayWindow.visible && root.wallpaperPath.length > 0
        sourceComponent: Component {
          Item {
            anchors.fill: parent

            Image {
              id: wallpaperSource
              anchors.fill: parent
              source: Util.fileUrl(root.wallpaperPath)
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              smooth: true
              visible: false
              sourceSize.width: Math.max(640, Math.round(overlayWindow.width / 2))
              sourceSize.height: Math.max(360, Math.round(overlayWindow.height / 2))
            }

            MultiEffect {
              anchors.fill: parent
              source: wallpaperSource
              visible: wallpaperSource.status === Image.Ready
              blurEnabled: true
              blur: 0.80
              blurMax: 56
              saturation: 0.36
              brightness: root.isDarkTheme ? -0.04 : 0.08
              autoPaddingEnabled: false
            }
          }
        }
      }

      // Frosted liquid-glass scrim gradient over wallpaper (also renders cleanly without wallpaper).
      Rectangle {
        anchors.fill: parent
        gradient: Gradient {
          GradientStop {
            position: 0.0
            color: root.isDarkTheme
              ? Util.alpha(Commons.Color.background, 0.50)
              : Util.alpha("#eef2f9", 0.58)
          }
          GradientStop {
            position: 0.55
            color: root.scrimTint
          }
          GradientStop {
            position: 1.0
            color: root.isDarkTheme
              ? Util.alpha("#090c14", 0.58)
              : Util.alpha("#dfe6f2", 0.64)
          }
        }
      }

      // Full-screen background click-to-close + scroll-wheel + horizontal swipe page switching.
      MouseArea {
        id: backdropMouse
        anchors.fill: parent
        enabled: root.opened
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property real pressStartX: 0
        property real pressStartY: 0
        property bool draggedHorizontally: false

        onPressed: function(mouse) {
          pressStartX = mouse.x
          pressStartY = mouse.y
          draggedHorizontally = false
        }
        onPositionChanged: function(mouse) {
          if (!pressed) return
          if (Math.abs(mouse.x - pressStartX) > Style.space(22)
              && Math.abs(mouse.x - pressStartX) > Math.abs(mouse.y - pressStartY) * 1.3) {
            draggedHorizontally = true
          }
        }
        onReleased: function(mouse) {
          var dx = mouse.x - pressStartX
          if (draggedHorizontally && Math.abs(dx) >= Style.space(56)) {
            if (dx < 0) root.setPage(root.currentPage + 1)
            else root.setPage(root.currentPage - 1)
            return
          }
          if (root.infoApp) {
            root.infoApp = null
            Qt.callLater(root.focusSearchField)
          } else {
            root.close()
          }
        }
        onWheel: function(wheel) {
          var delta = wheel.angleDelta.x !== 0 ? wheel.angleDelta.x : wheel.angleDelta.y
          var res = Util.wheelSteps(root.wheelAccumulator, delta)
          root.wheelAccumulator = res.remainder
          if (res.steps > 0) root.setPage(root.currentPage - 1)
          else if (res.steps < 0) root.setPage(root.currentPage + 1)
          wheel.accepted = true
        }
      }

      // Animated content layer (scale 0.96 -> 1.0, never from 0).
      Item {
        id: contentShell
        anchors.fill: parent
        scale: 0.96 + 0.04 * stageShell.revealProgress
        transformOrigin: Item.Center

        ColumnLayout {
          anchors.fill: parent
          anchors.topMargin: Style.space(16)
          anchors.bottomMargin: Style.space(14)
          anchors.leftMargin: root.horizontalGutter
          anchors.rightMargin: root.horizontalGutter
          spacing: Style.space(10)

          // --- Top Row: Centered Frosted Search Pill + Mode/Close Controls ---
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(42)

            // Centered glass search bar (WacOS launchpad.rs Tahoe proportions).
            Rectangle {
              id: searchPill
              anchors.centerIn: parent
              width: Math.min(Style.space(440), Math.max(Style.space(240), parent.width - Style.space(250)))
              height: Style.space(40)
              radius: height / 2
              color: searchInput.activeFocus ? root.glassSurfaceStrong : root.glassSurface
              border.width: 1
              border.color: searchInput.activeFocus ? Util.alpha(root.accentColor, 0.72) : root.glassBorder

              Behavior on color {
                ColorAnimation { duration: root.motionQuickMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
              }

              // Specular top rim highlight.
              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: Style.space(18)
                anchors.rightMargin: Style.space(18)
                height: 1
                color: root.glassHairlineTop
                opacity: 0.65
              }

              // Swallow clicks so clicking inside search pill doesn't close Launchpad.
              MouseArea {
                anchors.fill: parent
                onClicked: searchInput.forceActiveFocus()
              }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(16)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(8)

                PlainText {
                  text: "\u{F0349}"
                  font.pixelSize: Style.font.subtitle
                  color: searchInput.activeFocus ? root.accentColor : root.mutedText
                }

                Item {
                  Layout.fillWidth: true
                  Layout.fillHeight: true

                  PlainText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    visible: searchInput.text.length === 0
                    text: strings.t("search.placeholder")
                    font.pixelSize: Style.font.body
                    color: root.mutedText
                  }

                  TextInput {
                    id: searchInput
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    color: root.baseText
                    selectionColor: Util.alpha(root.accentColor, 0.38)
                    selectedTextColor: root.baseText
                    clip: true
                    onTextChanged: {
                      if (root.queryText !== text) {
                        root.queryText = text
                        root.currentPage = 0
                        root.selectedIndex = 0
                        root.rebuildApps()
                      }
                    }
                    Keys.onPressed: function(event) {
                      root.handleKeyEvent(event)
                    }
                  }
                }

                Rectangle {
                  visible: searchInput.text.length > 0
                  Layout.preferredWidth: Style.space(22)
                  Layout.preferredHeight: Style.space(22)
                  radius: height / 2
                  color: clearMouse.containsMouse ? root.glassPillHover : root.glassPillFill

                  PlainText {
                    anchors.centerIn: parent
                    text: "\u{F0156}"
                    font.pixelSize: Style.font.caption
                    color: root.baseText
                  }

                  MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      searchInput.text = ""
                      root.queryText = ""
                      root.currentPage = 0
                      root.selectedIndex = 0
                      root.rebuildApps()
                      searchInput.forceActiveFocus()
                    }
                  }
                }

                Rectangle {
                  Layout.preferredHeight: Style.space(22)
                  Layout.preferredWidth: countLabel.implicitWidth + Style.space(12)
                  radius: height / 2
                  color: root.glassPillFill

                  PlainText {
                    id: countLabel
                    anchors.centerIn: parent
                    text: strings.tn("apps.count", root.filteredApps.length).arg(Commons.I18n.formatNumber(root.filteredApps.length))
                    font.pixelSize: Style.font.caption
                    color: root.mutedText
                  }
                }
              }
            }

            // Right utility controls: Info & Pin (tremendo) mode toggle + Close button.
            RowLayout {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(8)

              Rectangle {
                id: editTogglePill
                Layout.preferredHeight: Style.space(32)
                Layout.preferredWidth: editToggleRow.implicitWidth + Style.space(20)
                radius: height / 2
                color: root.editMode
                  ? Util.alpha(root.accentColor, 0.28)
                  : (editMouse.containsMouse ? root.glassPillHover : root.glassSurface)
                border.width: 1
                border.color: root.editMode ? root.accentColor : root.glassBorder

                RowLayout {
                  id: editToggleRow
                  anchors.centerIn: parent
                  spacing: Style.space(6)

                  PlainText {
                    text: root.editMode ? "\u{F0156}" : "\u{F03EB}"
                    font.pixelSize: Style.font.caption
                    color: root.editMode ? root.accentColor : root.baseText
                  }

                  PlainText {
                    text: root.editMode ? strings.t("mode.edit.done") : strings.t("mode.edit")
                    font.pixelSize: Style.font.caption
                    font.bold: root.editMode
                    color: root.baseText
                  }
                }

                MouseArea {
                  id: editMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.editMode = !root.editMode
                    if (!root.editMode) root.infoApp = null
                    Qt.callLater(root.focusSearchField)
                  }
                }
              }

              Rectangle {
                Layout.preferredWidth: Style.space(32)
                Layout.preferredHeight: Style.space(32)
                radius: height / 2
                color: closeMouse.containsMouse ? root.glassPillHover : root.glassSurface
                border.width: 1
                border.color: root.glassBorder

                PlainText {
                  anchors.centerIn: parent
                  text: "\u{F0156}"
                  font.pixelSize: Style.font.body
                  color: root.baseText
                }

                MouseArea {
                  id: closeMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.close()
                }
              }
            }
          }

          // --- Category Filter Pills (WacOS Tahoe / macOS App Library) ---
          Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(34)

            Flickable {
              id: categoryFlick
              anchors.fill: parent
              contentWidth: Math.max(width, categoryRow.implicitWidth)
              contentHeight: height
              clip: true
              interactive: categoryRow.implicitWidth > width
              boundsBehavior: Flickable.StopAtBounds

              RowLayout {
                id: categoryRow
                width: implicitWidth
                height: parent.height
                x: Math.max(0, (categoryFlick.width - implicitWidth) / 2)
                spacing: Style.space(8)

                Repeater {
                  model: Model.CATEGORIES

                  Rectangle {
                    id: catPill
                    required property var modelData
                    readonly property bool isActive: root.selectedCategory === modelData.id
                    readonly property int catCount: root.categoryCounts[modelData.id] || 0

                    Layout.preferredHeight: Style.space(30)
                    Layout.preferredWidth: catContent.implicitWidth + Style.space(22)
                    radius: height / 2
                    color: isActive
                      ? Util.alpha(root.accentColor, root.isDarkTheme ? 0.34 : 0.24)
                      : (catMouse.containsMouse ? root.glassPillHover : root.glassSurface)
                    border.width: 1
                    border.color: isActive ? root.accentColor : root.glassBorder

                    Behavior on color {
                      ColorAnimation { duration: root.motionQuickMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                    }

                    RowLayout {
                      id: catContent
                      anchors.centerIn: parent
                      spacing: Style.space(6)

                      PlainText {
                        text: catPill.modelData.glyph
                        font.pixelSize: Style.font.caption
                        color: catPill.isActive ? root.accentColor : root.mutedText
                      }

                      PlainText {
                        text: strings.t(catPill.modelData.labelKey)
                        font.pixelSize: Style.font.caption
                        font.bold: catPill.isActive
                        color: root.baseText
                      }

                      PlainText {
                        visible: catPill.isActive || catMouse.containsMouse
                        text: Commons.I18n.formatNumber(catPill.catCount)
                        font.pixelSize: Math.max(10, Style.font.caption - 1)
                        color: root.mutedText
                      }
                    }

                    MouseArea {
                      id: catMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        root.setCategory(catPill.modelData.id)
                        Qt.callLater(root.focusSearchField)
                      }
                    }
                  }
                }
              }
            }
          }

          // --- Paginated Responsive App Grid ---
          Item {
            id: gridViewport
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Grid {
              id: appGrid
              visible: root.filteredApps.length > 0
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.verticalCenter: parent.verticalCenter
              anchors.horizontalCenterOffset: root.pageSlideOffset
              columns: root.gridColumns
              rowSpacing: Style.space(6)
              columnSpacing: Style.space(6)

              Repeater {
                model: root.pageApps

                Item {
                  id: tileSlot
                  required property var modelData
                  required property int index

                  readonly property bool isSelected: index === root.selectedIndex
                  readonly property bool isHovered: tileMouse.containsMouse
                  readonly property bool isFocused: isSelected || isHovered
                  readonly property int iconRadius: Math.round(root.iconSize * 0.24)

                  width: root.cellWidth
                  height: root.cellHeight

                  // Subtle active focus ring / hover halo (no heavy boxed chrome).
                  Rectangle {
                    anchors.fill: parent
                    anchors.margins: Style.space(4)
                    radius: Style.space(18)
                    color: tileSlot.isSelected
                      ? Util.alpha(root.accentColor, root.isDarkTheme ? 0.18 : 0.14)
                      : (tileSlot.isHovered
                        ? Util.alpha(root.baseText, root.isDarkTheme ? 0.08 : 0.06)
                        : (root.editMode ? Util.alpha(root.baseText, 0.04) : "transparent"))
                    border.width: tileSlot.isSelected ? 1.5 : (tileSlot.isHovered || root.editMode ? 1 : 0)
                    border.color: tileSlot.isSelected
                      ? Util.alpha(root.accentColor, 0.85)
                      : (root.editMode ? root.glassBorder : Util.alpha(root.baseText, 0.20))

                    Behavior on color {
                      ColorAnimation { duration: root.motionQuickMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                    }
                  }

                  ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: Style.space(10)
                    anchors.bottomMargin: Style.space(8)
                    anchors.leftMargin: Style.space(8)
                    anchors.rightMargin: Style.space(8)
                    spacing: Style.space(6)

                    // Icon container with macOS hover scale and Edit/Pin corner badges.
                    Item {
                      id: iconFrame
                      Layout.alignment: Qt.AlignHCenter
                      Layout.preferredWidth: root.iconSize
                      Layout.preferredHeight: root.iconSize

                      scale: tileMouse.pressed ? 0.94 : (tileSlot.isHovered ? 1.07 : 1.0)
                      Behavior on scale {
                        NumberAnimation {
                          duration: root.motionQuickMs
                          easing.type: Easing.Bezier
                          easing.bezierCurve: Style.easeOut
                        }
                      }

                      // Subtle ambient drop shadow beneath icon.
                      Rectangle {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: Style.space(3)
                        width: root.iconSize - Style.space(4)
                        height: root.iconSize - Style.space(4)
                        radius: tileSlot.iconRadius
                        color: root.shadowTint
                        opacity: appIconImg.visible ? 0.28 : 0.42
                      }

                      Image {
                        id: appIconImg
                        anchors.fill: parent
                        source: tileSlot.modelData.iconPath || ""
                        visible: appIconImg.source !== "" && appIconImg.status === Image.Ready
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        asynchronous: true
                        sourceSize.width: Math.max(64, root.iconSize * 2)
                        sourceSize.height: Math.max(64, root.iconSize * 2)
                      }

                      // Glass squircle fallback when desktop entry has no icon.
                      Rectangle {
                        anchors.fill: parent
                        visible: !appIconImg.visible
                        radius: tileSlot.iconRadius
                        color: root.glassSurfaceStrong
                        border.width: 1
                        border.color: root.glassBorder

                        PlainText {
                          anchors.centerIn: parent
                          text: tileSlot.modelData.categoryGlyph || "\u{F003B}"
                          font.pixelSize: Math.round(root.iconSize * 0.44)
                          color: root.accentColor
                        }
                      }

                      // Corner Info badge (visible in Info & Pin mode).
                      Rectangle {
                        visible: root.editMode
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.topMargin: -Style.space(5)
                        anchors.leftMargin: -Style.space(10)
                        width: Style.space(20)
                        height: Style.space(20)
                        radius: height / 2
                        color: root.glassSurfaceStrong
                        border.width: 1
                        border.color: root.glassBorder

                        PlainText {
                          anchors.centerIn: parent
                          text: "\u{F02FD}"
                          font.pixelSize: Math.max(10, Style.font.caption - 1)
                          color: root.accentColor
                        }
                      }

                      // Corner Pin-to-Dock badge (visible in Info & Pin mode, or subtly when pinned).
                      Rectangle {
                        visible: root.editMode || tileSlot.modelData.isPinned
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: -Style.space(5)
                        anchors.rightMargin: root.editMode ? -Style.space(10) : -Style.space(4)
                        width: root.editMode ? Style.space(20) : Style.space(9)
                        height: root.editMode ? Style.space(20) : Style.space(9)
                        radius: height / 2
                        color: tileSlot.modelData.isPinned ? root.accentColor : root.glassSurfaceStrong
                        border.width: 1
                        border.color: tileSlot.modelData.isPinned ? Util.alpha("#ffffff", 0.55) : root.glassBorder

                        PlainText {
                          visible: root.editMode
                          anchors.centerIn: parent
                          text: tileSlot.modelData.isPinned ? "\u{F0404}" : "\u{F0403}"
                          font.pixelSize: Math.max(10, Style.font.caption - 1)
                          color: tileSlot.modelData.isPinned ? root.onAccentText : root.baseText
                        }

                        MouseArea {
                          anchors.fill: parent
                          anchors.margins: -Style.space(4)
                          enabled: root.editMode
                          cursorShape: Qt.PointingHandCursor
                          onClicked: function(mouse) {
                            mouse.accepted = true
                            root.togglePinToDock(tileSlot.modelData)
                          }
                        }
                      }
                    }

                    PlainText {
                      Layout.fillWidth: true
                      Layout.alignment: Qt.AlignHCenter
                      horizontalAlignment: Text.AlignHCenter
                      verticalAlignment: Text.AlignTop
                      maximumLineCount: 2
                      wrapMode: Text.Wrap
                      lineHeight: 1.12
                      text: tileSlot.modelData.title
                      font.pixelSize: Style.font.caption
                      font.bold: tileSlot.isSelected
                      color: root.baseText
                    }
                  }

                  MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.selectedIndex = tileSlot.index
                    onClicked: function(mouse) {
                      if (mouse.button === Qt.RightButton || root.editMode) {
                        root.selectedIndex = tileSlot.index
                        root.infoApp = tileSlot.modelData
                      } else {
                        root.launchApp(tileSlot.modelData)
                      }
                    }
                  }
                }
              }
            }

            // Empty search / empty category state.
            ColumnLayout {
              visible: root.filteredApps.length === 0
              anchors.centerIn: parent
              width: Math.min(Style.space(420), parent.width - Style.space(40))
              spacing: Style.space(10)

              PlainText {
                Layout.alignment: Qt.AlignHCenter
                text: "\u{F003B}"
                font.pixelSize: Style.space(40)
                color: root.accentColor
                opacity: 0.72
              }

              PlainText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.queryText.length > 0
                  ? strings.t("empty.title").arg(root.queryText)
                  : strings.t("empty.category").arg(strings.t(Model.categoryLabelKey(root.selectedCategory)))
                font.pixelSize: Style.font.subtitle
                font.bold: true
                color: root.baseText
              }

              PlainText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: strings.t("empty.hint")
                font.pixelSize: Style.font.caption
                color: root.mutedText
              }

              Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Style.space(4)
                Layout.preferredHeight: Style.space(32)
                Layout.preferredWidth: resetLabel.implicitWidth + Style.space(28)
                radius: height / 2
                color: resetMouse.containsMouse ? root.glassPillHover : root.glassSurfaceStrong
                border.width: 1
                border.color: root.glassBorder

                PlainText {
                  id: resetLabel
                  anchors.centerIn: parent
                  text: strings.t("empty.reset")
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  color: root.baseText
                }

                MouseArea {
                  id: resetMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    searchInput.text = ""
                    root.queryText = ""
                    root.selectedCategory = "all"
                    root.currentPage = 0
                    root.selectedIndex = 0
                    root.rebuildApps()
                    Qt.callLater(root.focusSearchField)
                  }
                }
              }
            }
          }

          // --- Bottom Pagination Dots + Hint Footer ---
          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.space(8)

            RowLayout {
              Layout.alignment: Qt.AlignHCenter
              visible: root.filteredApps.length > 0
              spacing: Style.space(14)

              // Prev page button.
              Rectangle {
                readonly property bool canPrev: root.currentPage > 0
                Layout.preferredWidth: Style.space(28)
                Layout.preferredHeight: Style.space(28)
                radius: height / 2
                color: prevPageMouse.containsMouse && canPrev ? root.glassPillHover : root.glassSurface
                border.width: 1
                border.color: root.glassBorder
                opacity: canPrev ? 1.0 : 0.32

                PlainText {
                  anchors.centerIn: parent
                  text: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
                  font.pixelSize: Style.font.caption
                  color: root.baseText
                }

                MouseArea {
                  id: prevPageMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: parent.canPrev ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: if (parent.canPrev) root.setPage(root.currentPage - 1)
                }
              }

              // Clickable page indicator dots.
              RowLayout {
                spacing: Style.space(8)

                Repeater {
                  model: root.pageIndexes()

                  Rectangle {
                    id: pageDot
                    required property int modelData
                    readonly property bool isCurrent: modelData === root.currentPage

                    Layout.preferredWidth: isCurrent ? Style.space(20) : Style.space(8)
                    Layout.preferredHeight: Style.space(8)
                    radius: height / 2
                    color: isCurrent ? root.accentColor : root.baseText
                    opacity: isCurrent ? 1.0 : (dotHit.containsMouse ? 0.72 : 0.32)

                    Behavior on Layout.preferredWidth {
                      NumberAnimation { duration: root.motionPageMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                    }
                    Behavior on opacity {
                      NumberAnimation { duration: root.motionQuickMs; easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
                    }

                    MouseArea {
                      id: dotHit
                      anchors.fill: parent
                      anchors.margins: -Style.space(5)
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.setPage(pageDot.modelData)
                    }
                  }
                }
              }

              // Next page button.
              Rectangle {
                readonly property bool canNext: root.currentPage < root.pageCount - 1
                Layout.preferredWidth: Style.space(28)
                Layout.preferredHeight: Style.space(28)
                radius: height / 2
                color: nextPageMouse.containsMouse && canNext ? root.glassPillHover : root.glassSurface
                border.width: 1
                border.color: root.glassBorder
                opacity: canNext ? 1.0 : 0.32

                PlainText {
                  anchors.centerIn: parent
                  text: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
                  font.pixelSize: Style.font.caption
                  color: root.baseText
                }

                MouseArea {
                  id: nextPageMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: parent.canNext ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: if (parent.canNext) root.setPage(root.currentPage + 1)
                }
              }
            }

            PlainText {
              Layout.fillWidth: true
              horizontalAlignment: Text.AlignHCenter
              text: root.editMode ? strings.t("hint.edit") : strings.t("hint.navigate")
              font.pixelSize: Math.max(10, Style.font.caption - 1)
              color: root.mutedText
            }
          }
        }
      }

      // --- Quick App Info & Pin-to-Dock Frosted Card (Right-click or Info & Pin mode) ---
      Rectangle {
        visible: !!root.infoApp
        anchors.fill: parent
        color: Util.alpha("#000000", root.isDarkTheme ? 0.36 : 0.20)

        MouseArea {
          anchors.fill: parent
          onClicked: {
            root.infoApp = null
            Qt.callLater(root.focusSearchField)
          }
        }

        Rectangle {
          id: infoCard
          anchors.centerIn: parent
          width: Math.min(Style.space(440), parent.width - Style.space(48))
          height: infoLayout.implicitHeight + Style.space(36)
          radius: Style.space(22)
          color: root.glassSurfaceStrong
          border.width: 1
          border.color: root.glassBorder

          MouseArea {
            anchors.fill: parent
          }

          ColumnLayout {
            id: infoLayout
            anchors.fill: parent
            anchors.margins: Style.space(20)
            spacing: Style.space(12)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(14)

              Item {
                Layout.preferredWidth: Style.space(56)
                Layout.preferredHeight: Style.space(56)

                Image {
                  id: infoIcon
                  anchors.fill: parent
                  source: root.infoApp ? (root.infoApp.iconPath || "") : ""
                  visible: infoIcon.source !== "" && infoIcon.status === Image.Ready
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                }

                Rectangle {
                  anchors.fill: parent
                  visible: !infoIcon.visible
                  radius: Style.space(14)
                  color: root.glassPillFill
                  border.width: 1
                  border.color: root.glassBorder

                  PlainText {
                    anchors.centerIn: parent
                    text: root.infoApp ? (root.infoApp.categoryGlyph || "\u{F003B}") : "\u{F003B}"
                    font.pixelSize: Style.space(26)
                    color: root.accentColor
                  }
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(2)

                PlainText {
                  Layout.fillWidth: true
                  text: root.infoApp ? root.infoApp.title : ""
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                  color: root.baseText
                }

                PlainText {
                  Layout.fillWidth: true
                  text: root.infoApp ? strings.t(Model.categoryLabelKey(root.infoApp.categoryId)) : ""
                  font.pixelSize: Style.font.caption
                  color: root.accentColor
                }

                PlainText {
                  visible: !!root.infoApp && root.infoApp.isPinned
                  text: strings.t("badge.pinned")
                  font.pixelSize: Math.max(10, Style.font.caption - 1)
                  color: root.mutedText
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              height: 1
              color: root.glassBorder
            }

            GridLayout {
              Layout.fillWidth: true
              columns: 2
              columnSpacing: Style.space(12)
              rowSpacing: Style.space(6)

              PlainText { text: strings.t("info.id"); font.pixelSize: Style.font.caption; color: root.mutedText }
              PlainText {
                Layout.fillWidth: true
                text: root.infoApp ? root.infoApp.normalizedId : ""
                font.pixelSize: Style.font.caption
                color: root.baseText
              }

              PlainText { text: strings.t("info.category"); font.pixelSize: Style.font.caption; color: root.mutedText }
              PlainText {
                Layout.fillWidth: true
                text: root.infoApp
                  ? (strings.t(Model.categoryLabelKey(root.infoApp.categoryId))
                    + (root.infoApp.runInTerminal ? (" · " + strings.t("info.terminal")) : ""))
                  : ""
                font.pixelSize: Style.font.caption
                color: root.baseText
              }

              PlainText { text: strings.t("info.description"); font.pixelSize: Style.font.caption; color: root.mutedText }
              PlainText {
                Layout.fillWidth: true
                maximumLineCount: 2
                wrapMode: Text.Wrap
                text: root.infoApp && root.infoApp.comment ? root.infoApp.comment : strings.t("info.none")
                font.pixelSize: Style.font.caption
                color: root.baseText
              }

              PlainText { text: strings.t("info.keywords"); font.pixelSize: Style.font.caption; color: root.mutedText }
              PlainText {
                Layout.fillWidth: true
                maximumLineCount: 2
                wrapMode: Text.Wrap
                text: root.infoApp && root.infoApp.keywordsText ? root.infoApp.keywordsText : strings.t("info.none")
                font.pixelSize: Style.font.caption
                color: root.baseText
              }

              PlainText { text: strings.t("info.exec"); font.pixelSize: Style.font.caption; color: root.mutedText }
              PlainText {
                Layout.fillWidth: true
                text: root.infoApp && root.infoApp.execText ? root.infoApp.execText : strings.t("info.none")
                font.pixelSize: Style.font.caption
                color: root.baseText
              }
            }

            RowLayout {
              Layout.fillWidth: true
              Layout.topMargin: Style.space(6)
              spacing: Style.space(8)

              Rectangle {
                Layout.preferredHeight: Style.space(34)
                Layout.fillWidth: true
                radius: Style.space(10)
                color: launchBtnMouse.containsMouse ? Util.alpha(root.accentColor, 0.92) : root.accentColor

                PlainText {
                  anchors.centerIn: parent
                  text: strings.t("info.launch")
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  color: root.onAccentText
                }

                MouseArea {
                  id: launchBtnMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.infoApp) root.launchApp(root.infoApp)
                }
              }

              Rectangle {
                Layout.preferredHeight: Style.space(34)
                Layout.fillWidth: true
                radius: Style.space(10)
                color: pinBtnMouse.containsMouse ? root.glassPillHover : root.glassPillFill
                border.width: 1
                border.color: root.glassBorder

                RowLayout {
                  anchors.centerIn: parent
                  spacing: Style.space(5)
                  PlainText {
                    text: root.infoApp && root.infoApp.isPinned ? "\u{F0404}" : "\u{F0403}"
                    font.pixelSize: Style.font.caption
                    color: root.baseText
                  }
                  PlainText {
                    text: root.infoApp && root.infoApp.isPinned ? strings.t("info.unpin") : strings.t("info.pin")
                    font.pixelSize: Style.font.caption
                    color: root.baseText
                  }
                }

                MouseArea {
                  id: pinBtnMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.infoApp) root.togglePinToDock(root.infoApp)
                }
              }

              Rectangle {
                Layout.preferredHeight: Style.space(34)
                Layout.preferredWidth: copyLabel.implicitWidth + Style.space(20)
                radius: Style.space(10)
                color: copyBtnMouse.containsMouse ? root.glassPillHover : root.glassPillFill
                border.width: 1
                border.color: root.glassBorder

                PlainText {
                  id: copyLabel
                  anchors.centerIn: parent
                  text: strings.t("info.copyId")
                  font.pixelSize: Style.font.caption
                  color: root.baseText
                }

                MouseArea {
                  id: copyBtnMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (root.infoApp) root.copyDesktopId(root.infoApp)
                }
              }
            }
          }
        }
      }

      // Transient feedback pill (Pin/Unpin/Copy ID confirmation).
      Rectangle {
        visible: root.toastMessage.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(86)
        height: Style.space(32)
        width: toastText.implicitWidth + Style.space(28)
        radius: height / 2
        color: root.glassSurfaceStrong
        border.width: 1
        border.color: root.accentColor

        PlainText {
          id: toastText
          anchors.centerIn: parent
          text: root.toastMessage
          font.pixelSize: Style.font.caption
          font.bold: true
          color: root.baseText
        }
      }
    }
  }
}
