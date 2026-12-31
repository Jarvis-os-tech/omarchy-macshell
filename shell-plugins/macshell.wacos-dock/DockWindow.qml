import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

PanelWindow {
  id: window
  visible: window.present

  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

  property var dock: null

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property string backgroundMode: dock ? dock.backgroundMode : "auto"
  readonly property string stackViewMode: dock ? dock.stackViewMode : "grid"
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1

  readonly property int fullscreenMode: {
    var mode = 0
    var toplevels = Hyprland.toplevels.values || []
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values || []
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }

  readonly property bool present: !!dock && dock.visibility !== "off" && !!workspace
  readonly property bool shown: present && fullscreenMode < 2
  readonly property bool autohide: !!dock && (dock.visibility === "hidden" || fullscreenMode === 1 || (dock.visibility === "first-app" && occupied))
  readonly property bool shelfVisible: backgroundMode === "glassy" || (backgroundMode === "auto" && true)

  property bool revealed: false
  property var menuItem: null
  property real menuCenterAlong: -1
  property string utilityMenuKind: "" // "finder" | "launchpad" | "downloads" | "documents" | "trash" | ""
  property real utilityMenuCenterAlong: -1
  property string openStackKind: "" // "downloads" | "documents" | ""
  property bool trashConfirmOpen: false

  readonly property bool menuOpen: menuItem !== null
  readonly property bool utilityMenuOpen: utilityMenuKind.length > 0
  readonly property bool stackOpen: openStackKind.length > 0
  readonly property bool anyPopupOpen: menuOpen || utilityMenuOpen || stackOpen || trashConfirmOpen
  readonly property bool tucked: autohide && !(revealed || anyPopupOpen)
  readonly property bool contentShown: shown && !tucked

  // Pointer position along the dock strip for parabolic magnification (-1 when idle)
  property real pointerAlong: -1
  property string hoveredLabel: ""
  property real hoveredCenterAlong: 0
  property real hoveredLift: 0

  readonly property int edgeGap: Math.max(Style.spacing.xs, 8)
  readonly property int iconSize: Math.round(42 * Style.fontScale)
  readonly property int iconInset: Math.max(5, Math.round(Style.spacing.xs + 1))
  readonly property int slotSize: iconSize + iconInset * 2
  readonly property int pillPad: Style.spacing.xs + 3
  readonly property int pillRadius: Math.max(Style.cornerRadius, Math.round(slotSize * 0.36))
  readonly property int magReach: Math.round(slotSize * 2.55)
  readonly property int magMaxLift: 14

  readonly property int stackGridWidth: Style.space(348)
  readonly property int stackGridMaxHeight: Style.space(420)
  readonly property int stackFanHeight: Style.space(470)
  readonly property int popupRoom: window.vertical
    ? Style.space(420)
    : Math.max(stackGridMaxHeight, stackFanHeight) + Style.space(48)

  // Theme-reactive macOS Tahoe Liquid Glass tokens (dark + light aware)
  readonly property bool isLight: Util.luminance(Commons.Color.background) > 0.45
  readonly property color baseGlassTone: isLight
    ? Util.mix(Commons.Color.background, Qt.rgba(0.95, 0.96, 0.99, 1.0), 0.45)
    : Util.mix(Commons.Color.background, Qt.rgba(0.24, 0.25, 0.28, 1.0), 0.38)
  readonly property color glassFill: backgroundMode === "none"
    ? "transparent"
    : Util.alpha(baseGlassTone, isLight ? 0.64 : 0.56)
  readonly property color glassBorder: backgroundMode === "none"
    ? "transparent"
    : (isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.22))
  readonly property color glassInnerRim: backgroundMode === "none"
    ? "transparent"
    : (isLight ? Qt.rgba(1, 1, 1, 0.68) : Qt.rgba(1, 1, 1, 0.16))
  readonly property color glassSheenTop: backgroundMode === "none"
    ? "transparent"
    : (isLight ? Qt.rgba(1, 1, 1, 0.42) : Qt.rgba(1, 1, 1, 0.15))
  readonly property color glassSheenBottom: backgroundMode === "none"
    ? "transparent"
    : (isLight ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.05))
  readonly property color glassDivider: isLight
    ? Qt.rgba(0, 0, 0, 0.14)
    : Qt.rgba(1, 1, 1, 0.18)
  readonly property color shadowOuter: backgroundMode === "none"
    ? "transparent"
    : Qt.rgba(0, 0, 0, isLight ? 0.14 : 0.28)
  readonly property color shadowInner: backgroundMode === "none"
    ? "transparent"
    : Qt.rgba(0, 0, 0, isLight ? 0.10 : 0.24)
  readonly property color popupSurface: Util.alpha(
    isLight ? Util.mix(Commons.Color.popups.background, Qt.rgba(1, 1, 1, 1), 0.35)
            : Util.mix(Commons.Color.popups.background, Qt.rgba(0.15, 0.16, 0.19, 1), 0.30),
    isLight ? 0.88 : 0.84
  )
  readonly property color popupBorder: isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.18)

  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  readonly property var activeStackItems: {
    if (!dock || !openStackKind) return []
    var entries = dock.stackEntries
    return entries && Array.isArray(entries[openStackKind]) ? entries[openStackKind] : []
  }

  readonly property int activeStackTotal: {
    if (!dock || !openStackKind) return 0
    var totals = dock.stackTotals
    return totals && typeof totals[openStackKind] === "number" ? totals[openStackKind] : activeStackItems.length
  }

  readonly property Item activeStackSlot: openStackKind === "documents" ? documentsSlot : downloadsSlot

  readonly property string trashLabel: dock && dock.trashFull
    ? strings.tn("trashTooltipCount", dock.trashCount).arg(Commons.I18n.formatNumber(dock.trashCount, 0))
    : strings.t("trashTooltip")

  // Whether an unpinned running app divider is needed
  readonly property int firstUnpinnedIndex: {
    if (!dock) return -1
    var list = dock.items || []
    var sawPinned = false
    for (var i = 0; i < list.length; i++) {
      if (list[i].pinned) sawPinned = true
      else if (sawPinned) return i
    }
    return -1
  }

  color: "transparent"
  WlrLayershell.namespace: "wacos-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.edgeGap + window.slotSize + window.popupRoom : 0
  implicitHeight: window.vertical ? 0 : window.edgeGap + window.slotSize + window.popupRoom

  mask: Region {
    item: window.contentShown ? body : null
    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: contextMenu.showing ? contextMenu : null }
    Region { item: utilityMenu.showing ? utilityMenu : null }
    Region { item: stackPopup.showing && !window.isFanMode ? stackPopup : null }
    Region { item: fanOverlay.showing ? fanOverlay : null }
    Region { item: trashConfirmDialog.showing ? trashConfirmDialog : null }
  }

  readonly property bool isFanMode: window.stackViewMode === "fan"

  onAutohideChanged: window.revealed = false
  onShownChanged: {
    if (!shown) {
      closePopups()
      window.revealed = false
      window.pointerAlong = -1
      window.hoveredLabel = ""
      window.hoveredLift = 0
    }
  }

  Connections {
    target: window.dock
    ignoreUnknownSignals: true
    function onIpcOpenStack(kind) {
      if (Hyprland.focusedMonitor && window.monitor && Hyprland.focusedMonitor.id === window.monitor.id) {
        window.openStack(kind)
      }
    }
    function onIpcToggleStack(kind) {
      if (Hyprland.focusedMonitor && window.monitor && Hyprland.focusedMonitor.id === window.monitor.id) {
        window.toggleStack(kind)
      }
    }
    function onIpcClosePopups() {
      window.closePopups()
    }
  }

  Timer {
    id: hideTimer
    interval: 180
    repeat: false
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.anyPopupOpen) window.revealed = false
    }
  }

  Item {
    id: edgeTrigger
    readonly property int margin: Math.round((window.slotSize + window.edgeGap) / 2)
    readonly property int depth: window.tucked ? (window.edgeGap + 5) * 2 : window.edgeGap + window.slotSize + margin
    readonly property int length: (window.vertical ? body.height : body.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.anyPopupOpen
    windows: [window]
    onCleared: window.closePopups()
  }

  function openMenu(item, slot) {
    window.utilityMenuKind = ""
    window.utilityMenuCenterAlong = -1
    window.openStackKind = ""
    window.trashConfirmOpen = false
    window.menuItem = item
    window.menuCenterAlong = slot && slot.centerAlong !== undefined ? slot.centerAlong : -1
  }

  function openUtilityMenu(kind, slot) {
    window.menuItem = null
    window.menuCenterAlong = -1
    window.openStackKind = ""
    window.trashConfirmOpen = false
    if (kind === "trash" && window.dock) window.dock.refreshTrash()
    window.utilityMenuKind = kind
    window.utilityMenuCenterAlong = slot && slot.centerAlong !== undefined ? slot.centerAlong : -1
  }

  function openStack(kind) {
    var k = kind === "documents" ? "documents" : "downloads"
    window.revealed = true
    window.menuItem = null
    window.menuCenterAlong = -1
    window.utilityMenuKind = ""
    window.utilityMenuCenterAlong = -1
    window.trashConfirmOpen = false
    window.openStackKind = k
    if (window.dock) window.dock.loadStack(k)
  }

  function toggleStack(kind) {
    var k = kind === "documents" ? "documents" : "downloads"
    if (window.openStackKind === k) {
      window.closePopups()
      return
    }
    window.openStack(k)
  }

  function openTrashConfirm() {
    window.menuItem = null
    window.menuCenterAlong = -1
    window.utilityMenuKind = ""
    window.utilityMenuCenterAlong = -1
    window.openStackKind = ""
    if (window.dock) window.dock.refreshTrash()
    window.trashConfirmOpen = true
  }

  function closePopups() {
    window.menuItem = null
    window.menuCenterAlong = -1
    window.utilityMenuKind = ""
    window.utilityMenuCenterAlong = -1
    window.openStackKind = ""
    window.trashConfirmOpen = false
    if (window.autohide) hideTimer.restart()
  }

  function popupPosX(centerAlong, popupWidth) {
    if (window.position === "left") return body.x + body.width + window.edgeGap
    if (window.position === "right") return body.x - popupWidth - window.edgeGap
    var anchorX = body.x + (isFinite(centerAlong) && centerAlong > 0 ? centerAlong : body.width / 2)
    return Math.max(window.edgeGap, Math.min(window.width - popupWidth - window.edgeGap, anchorX - popupWidth / 2))
  }

  function popupPosY(centerAlong, popupHeight) {
    if (window.position === "top") return body.y + body.height + window.edgeGap + 8
    if (window.position === "bottom") return body.y - popupHeight - window.edgeGap - 10
    var anchorY = body.y + (isFinite(centerAlong) && centerAlong > 0 ? centerAlong : body.height / 2)
    return Math.max(window.edgeGap, Math.min(window.height - popupHeight - window.edgeGap, anchorY - popupHeight / 2))
  }

  function fileBadgeColor(name, isDir) {
    var cat = DockModel.fileCategory(name, isDir)
    if (cat === "folder") return Commons.Color.accent
    if (cat === "image") return Qt.rgba(0.29, 0.72, 0.96, 1.0)
    if (cat === "pdf") return Commons.Color.urgent
    if (cat === "video") return Qt.rgba(0.68, 0.45, 0.96, 1.0)
    if (cat === "audio") return Qt.rgba(0.96, 0.38, 0.56, 1.0)
    if (cat === "archive") return Commons.Color.warning
    if (cat === "code") return Qt.rgba(0.26, 0.78, 0.54, 1.0)
    return Util.alpha(Commons.Color.popups.text, 0.72)
  }

  // Liquid Glass Pill Shelf
  Item {
    id: body

    readonly property real tuckTarget: window.tucked ? window.slotSize + window.edgeGap * 2 + 8 : 0
    property real tuck: tuckTarget

    Behavior on tuck {
      NumberAnimation {
        duration: Style.duration(180)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    width: window.vertical ? window.slotSize : slots.implicitWidth + window.pillPad * 2
    height: window.vertical ? slots.implicitHeight + window.pillPad * 2 : window.slotSize

    x: window.position === "left" ? window.edgeGap - tuck
      : window.position === "right" ? window.width - width - window.edgeGap + tuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? window.edgeGap - tuck
      : window.position === "bottom" ? window.height - height - window.edgeGap + tuck
      : Math.round((window.height - height) / 2)

    opacity: window.shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

    // Soft outer ambient elevation shadow
    Rectangle {
      visible: window.backgroundMode !== "none"
      anchors.fill: parent
      anchors.leftMargin: -4
      anchors.rightMargin: -4
      anchors.topMargin: window.position === "top" ? -2 : -1
      anchors.bottomMargin: window.position === "bottom" ? -7 : -4
      radius: window.pillRadius + 5
      color: window.shadowOuter
      opacity: 0.42
    }

    // Tighter contact elevation shadow
    Rectangle {
      visible: window.backgroundMode !== "none"
      anchors.fill: parent
      anchors.leftMargin: -1
      anchors.rightMargin: -1
      anchors.topMargin: 0
      anchors.bottomMargin: window.position === "bottom" ? -3 : -1
      radius: window.pillRadius + 2
      color: window.shadowInner
      opacity: 0.50
    }

    // Main translucent Tahoe Liquid Glass pill
    Rectangle {
      id: glassPill
      anchors.fill: parent
      radius: window.pillRadius
      color: window.glassFill
      border.width: window.backgroundMode === "none" ? 0 : 1
      border.color: window.glassBorder
      clip: true

      Behavior on color { ColorAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      Behavior on border.color { ColorAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }

      // Specular Liquid Glass inner sheen (top bright highlight + subtle bottom rim)
      Rectangle {
        visible: window.backgroundMode !== "none"
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, parent.radius - 1)
        border.width: 1
        border.color: window.glassInnerRim
        gradient: Gradient {
          GradientStop { position: 0.0; color: window.glassSheenTop }
          GradientStop { position: 0.38; color: Qt.rgba(1, 1, 1, 0.02) }
          GradientStop { position: 0.78; color: Qt.rgba(1, 1, 1, 0.0) }
          GradientStop { position: 1.0; color: window.glassSheenBottom }
        }
      }
    }

    HoverHandler {
      id: bodyHover
      onHoveredChanged: {
        if (!hovered) {
          window.pointerAlong = -1
          window.hoveredLabel = ""
          window.hoveredLift = 0
          if (window.autohide) hideTimer.restart()
        }
      }
      onPointChanged: {
        window.pointerAlong = window.vertical ? point.position.y : point.position.x
      }
    }

    Grid {
      id: slots
      anchors.centerIn: parent
      columns: window.vertical ? 1 : 8
      rows: window.vertical ? 8 : 1
      spacing: 0

      // 1. Finder / Files button
      UtilitySlot {
        id: finderSlot
        iconUrl: window.dock ? window.dock.finderIcon : ""
        fallbackGlyph: "\u{F024B}"
        label: strings.t("finderTooltip")
        isActivePopup: window.utilityMenuKind === "finder"
        centerAlong: window.vertical ? (slots.y + y + height / 2) : (slots.x + x + width / 2)
        onLeftClicked: {
          window.closePopups()
          if (window.dock) window.dock.openFinder()
        }
        onRightClicked: window.openUtilityMenu("finder", finderSlot)
      }

      // 2. Launchpad launcher button
      UtilitySlot {
        id: launchpadSlot
        iconUrl: window.dock ? window.dock.launchpadIcon : ""
        fallbackGlyph: "\u{F0570}"
        label: strings.t("appsTooltip")
        isActivePopup: window.utilityMenuKind === "launchpad"
        centerAlong: window.vertical ? (slots.y + y + height / 2) : (slots.x + x + width / 2)
        onLeftClicked: {
          window.closePopups()
          if (window.dock) window.dock.openLaunchpad()
        }
        onRightClicked: window.openUtilityMenu("launchpad", launchpadSlot)
      }

      // Divider between left launchers and pinned/running apps
      GlassDivider {}

      // 3. Pinned + Running apps strip
      Grid {
        id: appGrid
        columns: window.vertical ? 1 : Math.max(1, appRepeater.count)
        rows: window.vertical ? Math.max(1, appRepeater.count) : 1
        spacing: 2

        Repeater {
          id: appRepeater
          model: window.dock ? window.dock.itemModel : null

          delegate: Item {
            id: slot
            required property string key
            required property int index

            readonly property var item: window.dock ? window.dock.itemFor(key) : null
            readonly property bool running: !!item && item.running
            readonly property bool active: !!item && item.active
            readonly property bool isHovered: slotMouse.containsMouse
            readonly property bool splitBefore: index > 0 && index === window.firstUnpinnedIndex
            readonly property int dividerPad: splitBefore ? 10 : 0

            width: window.vertical ? window.slotSize : window.slotSize + dividerPad
            height: window.vertical ? window.slotSize + dividerPad : window.slotSize

            readonly property real centerAlong: window.vertical
              ? (slots.y + appGrid.y + y + dividerPad + window.slotSize / 2)
              : (slots.x + appGrid.x + x + dividerPad + window.slotSize / 2)

            readonly property real magWeight: window.pointerAlong >= 0
              ? DockModel.magnificationWeight(centerAlong - window.pointerAlong, window.magReach)
              : (isHovered ? 1.0 : 0.0)

            readonly property real magScale: 1.0 + 0.48 * magWeight
            property real liftOffset: -Math.round(window.magMaxLift * magWeight)
            property real bounceOffset: 0

            Behavior on liftOffset { NumberAnimation { duration: Style.duration(95); easing.type: Easing.OutCubic } }

            // Optional hairline divider between pinned apps and unpinned running apps
            Rectangle {
              visible: slot.splitBefore
              color: window.glassDivider
              width: window.vertical ? Math.round(window.iconSize * 0.52) : 1
              height: window.vertical ? 1 : Math.round(window.iconSize * 0.52)
              x: window.vertical ? Math.round((parent.width - width) / 2) : 4
              y: window.vertical ? 4 : Math.round((parent.height - height) / 2)
            }

            // Bounded 3-hop launch bounce (only on explicit launch, never idle loop)
            SequentialAnimation {
              id: launchBounce
              NumberAnimation { target: slot; property: "bounceOffset"; to: -16; duration: Style.duration(130); easing.type: Easing.OutCubic }
              NumberAnimation { target: slot; property: "bounceOffset"; to: 0; duration: Style.duration(130); easing.type: Easing.OutCubic }
              NumberAnimation { target: slot; property: "bounceOffset"; to: -10; duration: Style.duration(110); easing.type: Easing.OutCubic }
              NumberAnimation { target: slot; property: "bounceOffset"; to: 0; duration: Style.duration(110); easing.type: Easing.OutCubic }
              NumberAnimation { target: slot; property: "bounceOffset"; to: -5; duration: Style.duration(95); easing.type: Easing.OutCubic }
              NumberAnimation { target: slot; property: "bounceOffset"; to: 0; duration: Style.duration(95); easing.type: Easing.OutCubic }
            }

            Connections {
              target: window.dock
              ignoreUnknownSignals: true
              function onAppLaunched(launchedKey) {
                if (launchedKey === slot.key && !window.vertical && Style.duration(120) > 0) {
                  launchBounce.restart()
                }
              }
            }

            onLiftOffsetChanged: {
              if (slotMouse.containsMouse) {
                window.hoveredLift = Math.abs(slot.liftOffset) + Math.round((slot.magScale - 1.0) * window.iconSize * 0.48)
              }
            }

            Item {
              id: iconCell
              width: window.slotSize
              height: window.slotSize
              x: window.vertical ? 0 : slot.dividerPad
              y: window.vertical ? slot.dividerPad : 0

              MouseArea {
                id: slotMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

                onEntered: {
                  if (window.dock && slot.item) {
                    window.hoveredLabel = window.dock.labelFor(slot.item)
                    window.hoveredCenterAlong = slot.centerAlong
                    window.hoveredLift = Math.abs(slot.liftOffset) + Math.round((slot.magScale - 1.0) * window.iconSize * 0.48)
                  }
                }
                onPositionChanged: {
                  if (window.dock && slot.item) {
                    window.hoveredLabel = window.dock.labelFor(slot.item)
                    window.hoveredCenterAlong = slot.centerAlong
                    window.hoveredLift = Math.abs(slot.liftOffset) + Math.round((slot.magScale - 1.0) * window.iconSize * 0.48)
                  }
                }
                onExited: {
                  if (window.dock && slot.item && window.hoveredLabel === window.dock.labelFor(slot.item)) {
                    window.hoveredLabel = ""
                    window.hoveredLift = 0
                  }
                }
                onClicked: function(event) {
                  if (!window.dock || !slot.item) return
                  if (event.button === Qt.RightButton) {
                    window.openMenu(slot.item, slot)
                    return
                  }
                  window.closePopups()
                  if (event.button === Qt.MiddleButton) window.dock.launch(slot.item)
                  else window.dock.activate(slot.item)
                }
              }

              Image {
                id: iconImage
                anchors.centerIn: parent
                width: window.iconSize
                height: window.iconSize
                source: window.dock && slot.item ? window.dock.iconFor(slot.item) : ""
                sourceSize: Qt.size(Math.round(window.iconSize * 2), Math.round(window.iconSize * 2))
                smooth: true
                mipmap: true
                scale: slotMouse.pressed ? 0.91 : slot.magScale
                transformOrigin: window.popOrigin

                transform: Translate {
                  x: window.position === "left" ? -slot.liftOffset : window.position === "right" ? slot.liftOffset : 0
                  y: window.position === "top" ? -slot.liftOffset : window.position === "bottom" ? (slot.liftOffset + slot.bounceOffset) : 0
                }

                Behavior on scale { NumberAnimation { duration: Style.duration(95); easing.type: Easing.OutCubic } }
              }

              // Running / Active indicator dot
              Rectangle {
                readonly property int dotW: slot.active ? 10 : 5
                readonly property int dotH: 4

                visible: slot.running
                width: window.vertical ? dotH : dotW
                height: window.vertical ? dotW : dotH
                radius: 2
                color: slot.active ? Commons.Color.accent : Util.alpha(Commons.Color.foreground, 0.72)

                anchors.horizontalCenter: window.vertical ? undefined : parent.horizontalCenter
                anchors.verticalCenter: window.vertical ? parent.verticalCenter : undefined
                anchors.bottom: window.position === "bottom" ? parent.bottom : undefined
                anchors.top: window.position === "top" ? parent.top : undefined
                anchors.left: window.position === "left" ? parent.left : undefined
                anchors.right: window.position === "right" ? parent.right : undefined
                anchors.margins: 2

                Behavior on width { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
              }
            }
          }
        }
      }

      // Divider between apps and right-side Stacks / Trash
      GlassDivider {}

      // 4. Downloads Stack button
      UtilitySlot {
        id: downloadsSlot
        iconUrl: window.dock ? window.dock.downloadsIcon : ""
        fallbackGlyph: "\u{F024D}"
        label: strings.t("downloadsTooltip")
        isActivePopup: window.openStackKind === "downloads" || window.utilityMenuKind === "downloads"
        centerAlong: window.vertical ? (slots.y + y + height / 2) : (slots.x + x + width / 2)
        onLeftClicked: window.toggleStack("downloads")
        onRightClicked: window.openUtilityMenu("downloads", downloadsSlot)
      }

      // 5. Documents Stack button
      UtilitySlot {
        id: documentsSlot
        iconUrl: window.dock ? window.dock.documentsIcon : ""
        fallbackGlyph: "\u{F024B}"
        label: strings.t("documentsTooltip")
        isActivePopup: window.openStackKind === "documents" || window.utilityMenuKind === "documents"
        centerAlong: window.vertical ? (slots.y + y + height / 2) : (slots.x + x + width / 2)
        onLeftClicked: window.toggleStack("documents")
        onRightClicked: window.openUtilityMenu("documents", documentsSlot)
      }

      // 6. Trash Can button (empty/full dynamic icon)
      UtilitySlot {
        id: trashSlot
        iconUrl: window.dock ? (window.dock.trashFull ? window.dock.trashFullIcon : window.dock.trashEmptyIcon) : ""
        fallbackGlyph: window.dock && window.dock.trashFull ? "\u{F0A79}" : "\u{F01B4}"
        label: window.trashLabel
        isActivePopup: window.utilityMenuKind === "trash" || window.trashConfirmOpen
        centerAlong: window.vertical ? (slots.y + y + height / 2) : (slots.x + x + width / 2)
        onLeftClicked: {
          window.closePopups()
          if (window.dock) window.dock.openTrash()
        }
        onRightClicked: window.openUtilityMenu("trash", trashSlot)
      }
    }
  }

  // Floating Liquid Glass Hover Tooltip Pill (tracks magnified icon top)
  Rectangle {
    id: tooltipPill
    readonly property bool showing: window.contentShown && !window.anyPopupOpen && window.hoveredLabel.length > 0
    visible: opacity > 0.01
    opacity: showing ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    width: tooltipText.implicitWidth + Style.spacing.md * 2
    height: tooltipText.implicitHeight + Style.spacing.xs * 2
    radius: Math.max(Style.cornerRadius, Math.round(height / 2))
    color: window.popupSurface
    border.width: 1
    border.color: window.popupBorder

    x: window.position === "left" ? body.x + body.width + 14 + window.hoveredLift
      : window.position === "right" ? body.x - width - 14 - window.hoveredLift
      : Math.max(window.edgeGap, Math.min(window.width - width - window.edgeGap, body.x + window.hoveredCenterAlong - width / 2))
    y: window.position === "top" ? body.y + body.height + 14 + window.hoveredLift
      : window.position === "bottom" ? body.y - height - 14 - window.hoveredLift
      : Math.max(window.edgeGap, Math.min(window.height - height - window.edgeGap, body.y + window.hoveredCenterAlong - height / 2))

    Text {
      id: tooltipText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: window.hoveredLabel
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.Medium
    }
  }

  // Right-click Context Menu for App Icons
  Rectangle {
    id: contextMenu
    readonly property bool showing: window.menuOpen && window.contentShown
    visible: opacity > 0.01
    opacity: showing ? 1 : 0
    scale: showing ? 1.0 : 0.96
    transformOrigin: window.popOrigin
    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

    width: Math.max(Style.space(196), Math.min(Style.space(280), menuCol.implicitWidth + Style.spacing.sm * 2))
    height: menuCol.implicitHeight + Style.spacing.sm * 2
    radius: Math.max(Style.cornerRadius, 14)
    color: window.popupSurface
    border.width: 1
    border.color: window.popupBorder

    x: window.popupPosX(window.menuCenterAlong, width)
    y: window.popupPosY(window.menuCenterAlong, height)

    // Subtle specular sheen
    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.glassSheenTop }
        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    Column {
      id: menuCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.sm
      spacing: 2

      // Running window list (if multiple windows open)
      Repeater {
        model: window.menuItem && window.menuItem.windows && window.menuItem.windows.length > 1
          ? window.menuItem.windows.slice(0, 8)
          : []
        delegate: MenuRow {
          required property var modelData
          required property int index
          iconGlyph: modelData.toplevel && modelData.toplevel.activated ? "\u{F012C}" : " "
          label: modelData.title ? String(modelData.title) : strings.t("windowCountFallback").arg(index + 1)
          onTriggered: {
            if (window.dock) window.dock.bringForward(modelData)
            window.closePopups()
          }
        }
      }

      MenuSeparator {
        visible: !!window.menuItem && window.menuItem.windows && window.menuItem.windows.length > 1
      }

      MenuRow {
        iconGlyph: "\u{F03CC}"
        label: window.menuItem && window.menuItem.running ? strings.t("focus") : strings.t("open")
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.activate(window.menuItem)
          window.closePopups()
        }
      }

      MenuRow {
        visible: !!window.menuItem && window.menuItem.running && !!window.dock && window.dock.canLaunchNewWindow(window.menuItem)
        iconGlyph: "\u{F0415}"
        label: strings.t("newWindow")
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.launch(window.menuItem)
          window.closePopups()
        }
      }

      MenuSeparator {}

      MenuRow {
        readonly property bool pinnedNow: !!window.menuItem && !!window.dock && window.dock.isPinned(window.menuItem.key)
        iconGlyph: pinnedNow ? "\u{F0404}" : "\u{F0403}"
        label: pinnedNow ? strings.t("removeFromDock") : strings.t("keepInDock")
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.setPinned(window.menuItem.key, !pinnedNow)
          window.closePopups()
        }
      }

      MenuRow {
        iconGlyph: "\u{F0770}"
        label: strings.t("showInFolder")
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.showInFolder(window.menuItem)
          window.closePopups()
        }
      }

      MenuSeparator { visible: !!window.menuItem && window.menuItem.running }

      MenuRow {
        visible: !!window.menuItem && window.menuItem.running
        iconGlyph: "\u{F0156}"
        label: strings.t("quit")
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.quit(window.menuItem)
          window.closePopups()
        }
      }

      MenuRow {
        visible: !!window.menuItem && window.menuItem.running
        iconGlyph: "\u{F0029}"
        label: strings.t("forceQuit")
        isDestructive: true
        onTriggered: {
          if (window.dock && window.menuItem) window.dock.forceQuit(window.menuItem)
          window.closePopups()
        }
      }
    }
  }

  // Right-click Context Menu for Utility Icons (Finder, Launchpad, Stacks, Trash)
  Rectangle {
    id: utilityMenu
    readonly property bool showing: window.utilityMenuOpen && window.contentShown
    visible: opacity > 0.01
    opacity: showing ? 1 : 0
    scale: showing ? 1.0 : 0.96
    transformOrigin: window.popOrigin
    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

    width: Math.max(Style.space(192), utilCol.implicitWidth + Style.spacing.sm * 2)
    height: utilCol.implicitHeight + Style.spacing.sm * 2
    radius: Math.max(Style.cornerRadius, 14)
    color: window.popupSurface
    border.width: 1
    border.color: window.popupBorder

    x: window.popupPosX(window.utilityMenuCenterAlong, width)
    y: window.popupPosY(window.utilityMenuCenterAlong, height)

    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.glassSheenTop }
        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    Column {
      id: utilCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.sm
      spacing: 2

      // Finder menu
      MenuRow {
        visible: window.utilityMenuKind === "finder"
        iconGlyph: "\u{F0770}"
        label: strings.t("open")
        onTriggered: { if (window.dock) window.dock.openFinder(); window.closePopups() }
      }
      MenuRow {
        visible: window.utilityMenuKind === "finder"
        iconGlyph: "\u{F02DC}"
        label: strings.t("openHome")
        onTriggered: { if (window.dock) window.dock.openFolder(window.dock.homeDir); window.closePopups() }
      }
      MenuRow {
        visible: window.utilityMenuKind === "finder"
        iconGlyph: "\u{F024D}"
        label: strings.t("downloadsTitle")
        onTriggered: { if (window.dock) window.dock.openFolder(window.dock.downloadsDir); window.closePopups() }
      }
      MenuRow {
        visible: window.utilityMenuKind === "finder"
        iconGlyph: "\u{F024B}"
        label: strings.t("documentsTitle")
        onTriggered: { if (window.dock) window.dock.openFolder(window.dock.documentsDir); window.closePopups() }
      }

      // Launchpad menu
      MenuRow {
        visible: window.utilityMenuKind === "launchpad"
        iconGlyph: "\u{F0570}"
        label: strings.t("openLaunchpad")
        onTriggered: { if (window.dock) window.dock.openLaunchpad(); window.closePopups() }
      }
      MenuRow {
        visible: window.utilityMenuKind === "launchpad"
        iconGlyph: "\u{F0279}"
        label: strings.t("openAppsMenu")
        onTriggered: { if (window.dock) window.dock.openAppsMenu(); window.closePopups() }
      }

      // Downloads / Documents Stack menu
      MenuRow {
        visible: window.utilityMenuKind === "downloads" || window.utilityMenuKind === "documents"
        iconGlyph: "\u{F0770}"
        label: window.utilityMenuKind === "documents" ? strings.t("openDocuments") : strings.t("openDownloads")
        onTriggered: {
          if (window.dock) window.dock.openFolder(window.dock.dirForStack(window.utilityMenuKind))
          window.closePopups()
        }
      }
      MenuRow {
        visible: window.utilityMenuKind === "downloads" || window.utilityMenuKind === "documents"
        iconGlyph: "\u{F024B}"
        label: strings.t("showStack")
        onTriggered: {
          var kind = window.utilityMenuKind
          window.openStack(kind)
        }
      }
      MenuSeparator {
        visible: window.utilityMenuKind === "downloads" || window.utilityMenuKind === "documents"
      }
      MenuRow {
        visible: window.utilityMenuKind === "downloads" || window.utilityMenuKind === "documents"
        iconGlyph: window.stackViewMode === "grid" ? "\u{F012C}" : "\u{F0570}"
        label: strings.t("stackViewAsGrid")
        isActiveItem: window.stackViewMode === "grid"
        onTriggered: {
          if (window.dock) window.dock.setStackViewMode("grid")
          window.closePopups()
        }
      }
      MenuRow {
        visible: window.utilityMenuKind === "downloads" || window.utilityMenuKind === "documents"
        iconGlyph: window.stackViewMode === "fan" ? "\u{F012C}" : "\u{F0279}"
        label: strings.t("stackViewAsFan")
        isActiveItem: window.stackViewMode === "fan"
        onTriggered: {
          if (window.dock) window.dock.setStackViewMode("fan")
          window.closePopups()
        }
      }

      // Trash menu
      Text {
        visible: window.utilityMenuKind === "trash"
        width: parent.width
        height: Style.space(24)
        leftPadding: Style.spacing.sm
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: window.dock && window.dock.trashFull
          ? strings.tn("trashItemCount", window.dock.trashCount).arg(Commons.I18n.formatNumber(window.dock.trashCount, 0))
          : strings.t("trashEmptyStatus")
        color: Util.alpha(Commons.Color.popups.text, 0.58)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
      MenuSeparator { visible: window.utilityMenuKind === "trash" }
      MenuRow {
        visible: window.utilityMenuKind === "trash"
        iconGlyph: "\u{F0770}"
        label: strings.t("openTrash")
        onTriggered: { if (window.dock) window.dock.openTrash(); window.closePopups() }
      }
      MenuRow {
        visible: window.utilityMenuKind === "trash"
        iconGlyph: "\u{F01B4}"
        label: strings.t("emptyTrashMenu")
        isDestructive: true
        isDisabled: !window.dock || !window.dock.trashFull
        onTriggered: window.openTrashConfirm()
      }
    }
  }

  // Downloads / Documents Stack Popup — GRID VIEW
  Rectangle {
    id: stackPopup
    readonly property bool showing: window.stackOpen && !window.isFanMode && window.contentShown
    property real openProgress: showing ? 1.0 : 0.0
    Behavior on openProgress {
      NumberAnimation {
        duration: Style.duration(280)
        easing.type: Easing.OutCubic
      }
    }

    visible: openProgress > 0.01
    opacity: openProgress
    scale: 0.65 + 0.35 * openProgress
    transformOrigin: window.popOrigin
    transform: Translate {
      x: window.position === "left" ? -(1.0 - stackPopup.openProgress) * 44
        : window.position === "right" ? (1.0 - stackPopup.openProgress) * 44 : 0
      y: window.position === "top" ? -(1.0 - stackPopup.openProgress) * 44
        : window.position === "bottom" ? (1.0 - stackPopup.openProgress) * 44 : 0
    }

    width: window.stackGridWidth
    height: Math.min(window.stackGridMaxHeight, stackCol.implicitHeight + Style.spacing.md * 2)
    radius: Math.max(Style.cornerRadius, 16)
    color: window.popupSurface
    border.width: 1
    border.color: window.popupBorder
    clip: true

    x: window.popupPosX(window.activeStackSlot ? window.activeStackSlot.centerAlong : -1, width)
    y: window.popupPosY(window.activeStackSlot ? window.activeStackSlot.centerAlong : -1, height)

    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      border.width: 1
      border.color: window.glassInnerRim
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.glassSheenTop }
        GradientStop { position: 0.30; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    Column {
      id: stackCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.md
      spacing: Style.spacing.xs

      // Header with title, count, and Grid/Fan switcher
      Item {
        width: parent.width
        height: Style.space(28)

        Row {
          anchors.verticalCenter: parent.verticalCenter
          anchors.left: parent.left
          spacing: Style.spacing.xs

          Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            source: window.dock
              ? (window.openStackKind === "documents" ? window.dock.documentsIcon : window.dock.downloadsIcon)
              : ""
            sourceSize: Qt.size(36, 36)
            smooth: true
            mipmap: true
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: window.openStackKind === "documents" ? strings.t("documentsTitle") : strings.t("downloadsTitle")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.weight: Font.DemiBold
          }

          Text {
            visible: !!window.dock && !window.dock.stackLoading && !window.dock.stackError
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.tn("stackCount", window.activeStackTotal).arg(Commons.I18n.formatNumber(window.activeStackTotal, 0))
            color: Util.alpha(Commons.Color.popups.text, 0.56)
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        // View mode toggle pills (Grid / Fan)
        Row {
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: parent.right
          spacing: 2

          StackModeChip {
            label: strings.t("stackViewGrid")
            selected: window.stackViewMode === "grid"
            onClicked: if (window.dock) window.dock.setStackViewMode("grid")
          }
          StackModeChip {
            label: strings.t("stackViewFan")
            selected: window.stackViewMode === "fan"
            onClicked: if (window.dock) window.dock.setStackViewMode("fan")
          }
        }
      }

      Rectangle { width: parent.width; height: 1; color: window.glassDivider }

      // Status lines
      Text {
        visible: !!window.dock && window.dock.stackLoading
        width: parent.width
        height: Style.space(72)
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: strings.t("stackLoading")
        color: Util.alpha(Commons.Color.popups.text, 0.65)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        visible: !!window.dock && !window.dock.stackLoading && window.dock.stackError
        width: parent.width
        height: Style.space(72)
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: strings.t("stackError")
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        visible: !!window.dock && !window.dock.stackLoading && !window.dock.stackError && window.activeStackItems.length === 0
        width: parent.width
        height: Style.space(72)
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: strings.t("stackEmpty")
        color: Util.alpha(Commons.Color.popups.text, 0.65)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      // 3-column macOS Stack Grid (up to 9 items)
      Grid {
        visible: !!window.dock && !window.dock.stackLoading && !window.dock.stackError && window.activeStackItems.length > 0
        width: parent.width
        columns: 3
        columnSpacing: Style.spacing.xs
        rowSpacing: Style.spacing.xs

        Repeater {
          model: window.activeStackItems.slice(0, 9)

          delegate: Rectangle {
            id: gridTile
            required property var modelData
            readonly property bool isDir: !!(modelData && modelData.isDir)
            readonly property string itemName: modelData && modelData.name ? String(modelData.name) : ""
            readonly property string itemMeta: isDir ? "" : DockModel.formatBytes(modelData ? modelData.size : 0)

            width: Math.floor((stackCol.width - Style.spacing.xs * 2) / 3)
            height: Style.space(90)
            radius: Math.max(8, Style.cornerRadius)
            color: tileMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.12) : "transparent"

            Behavior on color { ColorAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

            MouseArea {
              id: tileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (window.dock && gridTile.modelData && gridTile.modelData.path)
                  window.dock.openStackFile(gridTile.modelData.path)
                window.closePopups()
              }
            }

            Column {
              anchors.centerIn: parent
              width: parent.width - Style.spacing.xs * 2
              spacing: 4

              Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 42
                height: 42
                radius: 10
                color: Util.alpha(window.fileBadgeColor(gridTile.itemName, gridTile.isDir), 0.18)
                border.width: 1
                border.color: Util.alpha(window.fileBadgeColor(gridTile.itemName, gridTile.isDir), 0.34)

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: DockModel.fileGlyph(gridTile.itemName, gridTile.isDir)
                  color: window.fileBadgeColor(gridTile.itemName, gridTile.isDir)
                  font.family: Style.font.family
                  font.pixelSize: 22
                }
              }

              Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: gridTile.itemName
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                elide: Text.ElideMiddle
                maximumLineCount: 1
              }

              Text {
                visible: gridTile.itemMeta.length > 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: gridTile.itemMeta
                color: Util.alpha(Commons.Color.popups.text, 0.50)
                font.family: Style.font.family
                font.pixelSize: Math.max(9, Style.font.caption - 1)
              }
            }
          }
        }
      }

      Rectangle { width: parent.width; height: 1; color: window.glassDivider }

      MenuRow {
        iconGlyph: "\u{F0770}"
        label: window.openStackKind === "documents" ? strings.t("openDocuments") : strings.t("openDownloads")
        onTriggered: {
          if (window.dock) window.dock.openFolder(window.dock.dirForStack(window.openStackKind))
          window.closePopups()
        }
      }
    }
  }

  // Downloads / Documents Stack Popup — CURVED FAN VIEW (WacOS pilhas.rs)
  Item {
    id: fanOverlay
    readonly property bool showing: window.stackOpen && window.isFanMode && window.contentShown
    property real openProgress: showing ? 1.0 : 0.0
    Behavior on openProgress {
      NumberAnimation {
        duration: Style.duration(280)
        easing.type: Easing.OutCubic
      }
    }
    readonly property var fanItems: window.activeStackItems.slice(0, 7)
    readonly property int rowStep: Style.space(46)
    readonly property int rowHeight: Style.space(40)
    readonly property real anchorX: window.activeStackSlot
      ? body.x + window.activeStackSlot.centerAlong
      : window.width - 120
    readonly property int totalRows: Math.max(1, fanItems.length) + 1

    visible: openProgress > 0.01
    opacity: openProgress
    scale: 0.65 + 0.35 * openProgress
    transformOrigin: window.popOrigin
    transform: Translate {
      y: window.position === "top"
        ? -(1.0 - fanOverlay.openProgress) * 52
        : (1.0 - fanOverlay.openProgress) * 52
    }

    width: Style.space(340)
    height: totalRows * rowStep + Style.space(40)

    x: Math.max(window.edgeGap, Math.min(window.width - width - window.edgeGap, anchorX - width + Style.space(76)))
    y: window.position === "top"
      ? body.y + body.height + window.edgeGap + 8
      : Math.max(window.edgeGap, body.y - height - window.edgeGap - 6)

    // Floating header bar with Grid/Fan switch
    Rectangle {
      id: fanHeader
      width: fanHeaderRow.implicitWidth + Style.spacing.md
      height: Style.space(30)
      radius: 15
      color: window.popupSurface
      border.width: 1
      border.color: window.popupBorder
      anchors.right: parent.right
      anchors.top: parent.top

      Row {
        id: fanHeaderRow
        anchors.centerIn: parent
        spacing: Style.spacing.xs

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: window.openStackKind === "documents" ? strings.t("documentsTitle") : strings.t("downloadsTitle")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.DemiBold
        }

        StackModeChip {
          label: strings.t("stackViewGrid")
          selected: window.stackViewMode === "grid"
          onClicked: if (window.dock) window.dock.setStackViewMode("grid")
        }

        StackModeChip {
          label: strings.t("stackViewFan")
          selected: window.stackViewMode === "fan"
          onClicked: if (window.dock) window.dock.setStackViewMode("fan")
        }
      }
    }

    // Fan items curving upward from the dock icon (bottom item index 0)
    Repeater {
      model: fanOverlay.fanItems

      delegate: Item {
        id: fanRow
        required property var modelData
        required property int index
        readonly property int curveShift: DockModel.fanOffsetX(index, 1.35)
        readonly property bool isDir: !!(modelData && modelData.isDir)
        readonly property string itemName: modelData && modelData.name ? String(modelData.name) : ""

        height: fanOverlay.rowHeight
        width: fanOverlay.width - curveShift
        x: Math.max(0, fanOverlay.width - width - Math.round(curveShift * 0.25))
        y: fanOverlay.height - (index + 1) * fanOverlay.rowStep

        // Floating glass label pill to the left of the fanned icon
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: fanIconBadge.left
          anchors.rightMargin: Style.spacing.sm
          width: Math.min(Style.space(220), fanLabelText.implicitWidth + Style.spacing.md * 1.6)
          height: Style.space(28)
          radius: 14
          color: fanMouse.containsMouse
            ? Util.alpha(Commons.Color.accent, 0.28)
            : window.popupSurface
          border.width: 1
          border.color: fanMouse.containsMouse
            ? Util.alpha(Commons.Color.accent, 0.55)
            : window.popupBorder

          Text {
            id: fanLabelText
            anchors.centerIn: parent
            width: Math.min(Style.space(196), implicitWidth)
            textFormat: Text.PlainText
            text: fanRow.itemName
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideMiddle
          }
        }

        // Fanned icon tile
        Rectangle {
          id: fanIconBadge
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: parent.right
          width: 40
          height: 40
          radius: 11
          color: window.popupSurface
          border.width: 1
          border.color: fanMouse.containsMouse
            ? Commons.Color.accent
            : Util.alpha(window.fileBadgeColor(fanRow.itemName, fanRow.isDir), 0.45)
          scale: fanMouse.containsMouse ? 1.12 : 1.0
          Behavior on scale { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: DockModel.fileGlyph(fanRow.itemName, fanRow.isDir)
            color: window.fileBadgeColor(fanRow.itemName, fanRow.isDir)
            font.family: Style.font.family
            font.pixelSize: 20
          }
        }

        MouseArea {
          id: fanMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (window.dock && fanRow.modelData && fanRow.modelData.path)
              window.dock.openStackFile(fanRow.modelData.path)
            window.closePopups()
          }
        }
      }
    }

    // Fan empty / loading / error state pill
    Rectangle {
      visible: fanOverlay.fanItems.length === 0
      anchors.right: parent.right
      y: Math.max(Style.space(38), fanOverlay.height - fanOverlay.rowStep * 2)
      width: fanStatusText.implicitWidth + Style.spacing.lg
      height: Style.space(30)
      radius: 15
      color: window.popupSurface
      border.width: 1
      border.color: window.popupBorder

      Text {
        id: fanStatusText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: window.dock && window.dock.stackLoading
          ? strings.t("stackLoading")
          : (window.dock && window.dock.stackError ? strings.t("stackError") : strings.t("stackEmpty"))
        color: window.dock && window.dock.stackError ? Commons.Color.urgent : Util.alpha(Commons.Color.popups.text, 0.72)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }

    // "Open in Files" button at top of the fan arc
    Rectangle {
      id: fanOpenBtn
      anchors.right: parent.right
      anchors.rightMargin: Math.round(DockModel.fanOffsetX(fanOverlay.fanItems.length, 1.35) * 0.25)
      y: Math.max(Style.space(36), fanOverlay.height - (fanOverlay.fanItems.length + 1) * fanOverlay.rowStep)
      width: fanOpenRow.implicitWidth + Style.spacing.md * 1.6
      height: Style.space(32)
      radius: 16
      color: fanOpenMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.28) : window.popupSurface
      border.width: 1
      border.color: fanOpenMouse.containsMouse ? Util.alpha(Commons.Color.accent, 0.55) : window.popupBorder

      Row {
        id: fanOpenRow
        anchors.centerIn: parent
        spacing: Style.spacing.xs

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "\u{F0770}"
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("openInFiles")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.Medium
        }
      }

      MouseArea {
        id: fanOpenMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (window.dock) window.dock.openFolder(window.dock.dirForStack(window.openStackKind))
          window.closePopups()
        }
      }
    }
  }

  // Empty Trash Confirmation Liquid-Glass Dialog
  Rectangle {
    id: trashConfirmDialog
    readonly property bool showing: window.trashConfirmOpen && window.contentShown
    visible: opacity > 0.01
    opacity: showing ? 1 : 0
    scale: showing ? 1.0 : 0.96
    transformOrigin: window.popOrigin
    Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

    width: Style.space(264)
    height: confirmCol.implicitHeight + Style.spacing.md * 2
    radius: Math.max(Style.cornerRadius, 16)
    color: window.popupSurface
    border.width: 1
    border.color: window.popupBorder

    x: window.popupPosX(trashSlot.centerAlong, width)
    y: window.popupPosY(trashSlot.centerAlong, height)

    Rectangle {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, parent.radius - 1)
      border.width: 1
      border.color: window.glassInnerRim
      gradient: Gradient {
        GradientStop { position: 0.0; color: window.glassSheenTop }
        GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.0) }
      }
    }

    Column {
      id: confirmCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.spacing.md
      spacing: Style.spacing.sm

      Image {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 44
        height: 44
        source: window.dock ? window.dock.trashFullIcon : ""
        sourceSize: Qt.size(88, 88)
        smooth: true
        mipmap: true
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: strings.t("emptyTrashTitle")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.weight: Font.DemiBold
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: strings.tn("emptyTrashConfirmBody", window.dock ? window.dock.trashCount : 0)
          .arg(Commons.I18n.formatNumber(window.dock ? window.dock.trashCount : 0, 0))
        color: Util.alpha(Commons.Color.popups.text, 0.72)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Row {
        width: parent.width
        spacing: Style.spacing.xs

        Rectangle {
          width: Math.floor((parent.width - Style.spacing.xs) / 2)
          height: Style.space(32)
          radius: 8
          color: cancelMouse.containsMouse
            ? Util.alpha(Commons.Color.foreground, 0.16)
            : Util.alpha(Commons.Color.foreground, 0.09)
          border.width: 1
          border.color: window.glassBorder

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("cancel")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.Medium
          }

          MouseArea {
            id: cancelMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: window.closePopups()
          }
        }

        Rectangle {
          width: Math.floor((parent.width - Style.spacing.xs) / 2)
          height: Style.space(32)
          radius: 8
          color: emptyMouse.containsMouse
            ? Commons.Color.urgent
            : Util.alpha(Commons.Color.urgent, 0.85)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: strings.t("emptyTrash")
            color: "#ffffff"
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.DemiBold
          }

          MouseArea {
            id: emptyMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (window.dock) window.dock.emptyTrash()
              window.closePopups()
            }
          }
        }
      }
    }
  }

  // Reusable Components
  component GlassDivider: Item {
    width: window.vertical ? window.slotSize : 11
    height: window.vertical ? 11 : window.slotSize

    Rectangle {
      anchors.centerIn: parent
      width: window.vertical ? Math.round(window.iconSize * 0.62) : 1
      height: window.vertical ? 1 : Math.round(window.iconSize * 0.62)
      color: window.glassDivider
    }
  }

  component UtilitySlot: Item {
    id: uSlot
    property url iconUrl: ""
    property string fallbackGlyph: ""
    property string label: ""
    property bool isActivePopup: false
    property real centerAlong: 0
    signal leftClicked()
    signal rightClicked()

    width: window.slotSize
    height: window.slotSize

    readonly property bool isHovered: uMouse.containsMouse
    readonly property real magWeight: window.pointerAlong >= 0
      ? DockModel.magnificationWeight(centerAlong - window.pointerAlong, window.magReach)
      : (isHovered ? 1.0 : 0.0)
    readonly property real magScale: 1.0 + 0.36 * magWeight
    property real liftOffset: -Math.round(9 * magWeight)

    Behavior on liftOffset { NumberAnimation { duration: Style.duration(95); easing.type: Easing.OutCubic } }

    onLiftOffsetChanged: {
      if (uMouse.containsMouse) {
        window.hoveredLift = Math.abs(uSlot.liftOffset) + Math.round((uSlot.magScale - 1.0) * window.iconSize * 0.44)
      }
    }

    MouseArea {
      id: uMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onEntered: {
        window.hoveredLabel = uSlot.label
        window.hoveredCenterAlong = uSlot.centerAlong
        window.hoveredLift = Math.abs(uSlot.liftOffset) + Math.round((uSlot.magScale - 1.0) * window.iconSize * 0.44)
      }
      onPositionChanged: {
        window.hoveredLabel = uSlot.label
        window.hoveredCenterAlong = uSlot.centerAlong
        window.hoveredLift = Math.abs(uSlot.liftOffset) + Math.round((uSlot.magScale - 1.0) * window.iconSize * 0.44)
      }
      onExited: {
        if (window.hoveredLabel === uSlot.label) {
          window.hoveredLabel = ""
          window.hoveredLift = 0
        }
      }
      onClicked: function(event) {
        if (event.button === Qt.RightButton) uSlot.rightClicked()
        else uSlot.leftClicked()
      }
    }

    Item {
      anchors.centerIn: parent
      width: window.iconSize
      height: window.iconSize
      scale: uMouse.pressed ? 0.91 : uSlot.magScale
      transformOrigin: window.popOrigin

      transform: Translate {
        x: window.position === "left" ? -uSlot.liftOffset : window.position === "right" ? uSlot.liftOffset : 0
        y: window.position === "top" ? -uSlot.liftOffset : window.position === "bottom" ? uSlot.liftOffset : 0
      }

      Behavior on scale { NumberAnimation { duration: Style.duration(95); easing.type: Easing.OutCubic } }

      Image {
        id: uImg
        anchors.fill: parent
        source: uSlot.iconUrl
        sourceSize: Qt.size(Math.round(window.iconSize * 2), Math.round(window.iconSize * 2))
        smooth: true
        mipmap: true
        visible: status === Image.Ready
      }

      Rectangle {
        visible: uImg.status !== Image.Ready
        anchors.fill: parent
        radius: Math.max(Style.cornerRadius, Math.round(window.iconSize * 0.28))
        color: uSlot.isActivePopup
          ? Util.alpha(Commons.Color.accent, 0.28)
          : Util.alpha(Commons.Color.foreground, 0.12)
        border.width: 1
        border.color: uSlot.isActivePopup
          ? Util.alpha(Commons.Color.accent, 0.55)
          : window.glassBorder

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: uSlot.fallbackGlyph
          color: uSlot.isActivePopup ? Commons.Color.accent : Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Math.round(window.iconSize * 0.54)
        }
      }
    }

    // Subtle open indicator dot under active utility popup
    Rectangle {
      visible: uSlot.isActivePopup
      width: window.vertical ? 4 : 6
      height: window.vertical ? 6 : 4
      radius: 2
      color: Commons.Color.accent
      anchors.horizontalCenter: window.vertical ? undefined : parent.horizontalCenter
      anchors.verticalCenter: window.vertical ? parent.verticalCenter : undefined
      anchors.bottom: window.position === "bottom" ? parent.bottom : undefined
      anchors.top: window.position === "top" ? parent.top : undefined
      anchors.left: window.position === "left" ? parent.left : undefined
      anchors.right: window.position === "right" ? parent.right : undefined
      anchors.margins: 2
    }
  }

  component StackModeChip: Rectangle {
    id: chip
    property string label: ""
    property bool selected: false
    signal clicked()

    width: chipText.implicitWidth + Style.spacing.sm * 1.6
    height: Style.space(22)
    radius: 11
    color: chip.selected
      ? Util.alpha(Commons.Color.accent, 0.28)
      : (chipMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.14) : Util.alpha(Commons.Color.foreground, 0.06))
    border.width: 1
    border.color: chip.selected ? Util.alpha(Commons.Color.accent, 0.55) : "transparent"

    Text {
      id: chipText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: chip.label
      color: chip.selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.78)
      font.family: Style.font.family
      font.pixelSize: Math.max(10, Style.font.caption)
      font.weight: chip.selected ? Font.DemiBold : Font.Normal
    }

    MouseArea {
      id: chipMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.clicked()
    }
  }

  component MenuSeparator: Rectangle {
    width: parent ? parent.width : 0
    height: 1
    color: window.glassDivider
  }

  component MenuRow: Rectangle {
    id: row
    property string label: ""
    property string iconGlyph: ""
    property bool isDestructive: false
    property bool isActiveItem: false
    property bool isDisabled: false
    signal triggered()

    width: parent ? parent.width : 0
    height: Style.spacing.popupRowHeight
    radius: Math.max(6, Style.cornerRadius)
    color: !row.isDisabled && rowMouse.containsMouse ? Util.alpha(Commons.Color.foreground, 0.12) : "transparent"
    opacity: row.isDisabled ? 0.42 : 1.0

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: !row.isDisabled
      cursorShape: row.isDisabled ? Qt.ArrowCursor : Qt.PointingHandCursor
      onClicked: row.triggered()
    }

    Row {
      anchors.fill: parent
      anchors.leftMargin: Style.spacing.sm
      anchors.rightMargin: Style.spacing.sm
      spacing: Style.spacing.xs

      Text {
        visible: row.iconGlyph.length > 0
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(18)
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: row.iconGlyph
        color: row.isDestructive
          ? Commons.Color.urgent
          : (row.isActiveItem ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.72))
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, parent.width - (row.iconGlyph.length > 0 ? Style.space(26) : 0))
        textFormat: Text.PlainText
        text: row.label
        color: row.isDestructive ? Commons.Color.urgent : Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.weight: row.isActiveItem ? Font.DemiBold : Font.Normal
        elide: Text.ElideRight
      }
    }
  }
}
