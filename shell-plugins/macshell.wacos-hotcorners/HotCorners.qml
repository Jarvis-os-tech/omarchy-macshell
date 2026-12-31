import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "HotCornersModel.js" as Model

Item {
  id: root

  property var shell: null
  property var manifest: null

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Persisted state under ~/.local/state/wacos-hotcorners/config.json
  readonly property string configDir: Quickshell.env("HOME") + "/.local/state/wacos-hotcorners"
  readonly property string configPath: configDir + "/config.json"

  // Never collide with Item properties (state, visible, enabled, width, opacity)
  property bool cornersActive: true
  property int dwellDelayMs: Model.DEFAULT_DELAY_MS
  property var cornerActions: Model.defaultCornersCopy()
  property var coolingCorners: ({
    topLeft: false,
    topRight: false,
    bottomLeft: false,
    bottomRight: false
  })
  property bool configLoaded: false
  property bool configPendingSave: false
  property string lastTriggeredCorner: ""
  property string lastTriggeredAction: ""

  readonly property bool isLocked: !!(root.shell && root.shell.sessionLocked)
  readonly property bool serviceActive: root.cornersActive && !root.isLocked
  readonly property bool isDarkSurface: Util.luminance(Commons.Color.background) < 0.5
  readonly property color glowOuterColor: Util.alpha(Commons.Color.accent, root.isDarkSurface ? 0.34 : 0.28)
  readonly property color glowInnerColor: Util.alpha(Commons.Color.foreground, root.isDarkSurface ? 0.52 : 0.38)

  function actionForCorner(cornerId) {
    if (!root.cornerActions) return "none"
    var action = root.cornerActions[cornerId]
    return action ? String(action) : "none"
  }

  function isCornerCooling(cornerId) {
    return !!(root.coolingCorners && root.coolingCorners[cornerId] === true)
  }

  function isCornerMapped(cornerId) {
    return root.serviceActive && root.actionForCorner(cornerId) !== "none"
  }

  function snapshotConfig() {
    return {
      active: root.cornersActive,
      delayMs: root.dwellDelayMs,
      corners: Model.copyCorners(root.cornerActions)
    }
  }

  function snapshotStatus() {
    return {
      active: root.cornersActive,
      serviceActive: root.serviceActive,
      locked: root.isLocked,
      delayMs: root.dwellDelayMs,
      cooldownMs: Model.COOLDOWN_MS,
      triggerSizePx: Model.TRIGGER_SIZE_PX,
      corners: Model.copyCorners(root.cornerActions),
      cooling: {
        topLeft: root.isCornerCooling("topLeft"),
        topRight: root.isCornerCooling("topRight"),
        bottomLeft: root.isCornerCooling("bottomLeft"),
        bottomRight: root.isCornerCooling("bottomRight")
      },
      lastTriggeredCorner: root.lastTriggeredCorner,
      lastTriggeredAction: root.lastTriggeredAction,
      allowedActions: Model.VALID_ACTIONS.slice(),
      screens: Quickshell.screens ? Quickshell.screens.length : 0
    }
  }

  function applyConfig(cfg) {
    var clean = Model.sanitizeConfig(cfg)
    root.cornersActive = clean.active
    root.dwellDelayMs = clean.delayMs
    root.cornerActions = clean.corners
  }

  function saveConfigNow() {
    if (!root.configLoaded) return
    if (configSaveProc.running) {
      root.configPendingSave = true
      return
    }
    var payload = JSON.stringify(root.snapshotConfig(), null, 2)
    configSaveProc.command = [
      "python3", "-c",
      "import os, sys; p, data = sys.argv[1], sys.argv[2]; os.makedirs(os.path.dirname(p), exist_ok=True); tmp = p + '.tmp'; f = open(tmp, 'w', encoding='utf-8'); f.write(data); f.close(); os.replace(tmp, p)",
      root.configPath,
      payload
    ]
    configSaveProc.running = true
  }

  function setCornerCoolingFlag(cornerId, flag) {
    var next = {
      topLeft: root.isCornerCooling("topLeft"),
      topRight: root.isCornerCooling("topRight"),
      bottomLeft: root.isCornerCooling("bottomLeft"),
      bottomRight: root.isCornerCooling("bottomRight")
    }
    next[cornerId] = !!flag
    root.coolingCorners = next
  }

  function cooldownTimerFor(cornerId) {
    if (cornerId === "topLeft") return cooldownTopLeft
    if (cornerId === "topRight") return cooldownTopRight
    if (cornerId === "bottomLeft") return cooldownBottomLeft
    if (cornerId === "bottomRight") return cooldownBottomRight
    return null
  }

  function startCooldown(cornerId) {
    root.setCornerCoolingFlag(cornerId, true)
    var timer = root.cooldownTimerFor(cornerId)
    if (timer) timer.restart()
  }

  function executeCorner(cornerId, ignoreCooldown) {
    var normCorner = Model.normalizeCorner(cornerId)
    if (!normCorner) return "invalid-corner"
    if (root.isLocked) return "locked"

    var action = root.actionForCorner(normCorner)
    if (action === "none") return "none"

    if (!ignoreCooldown && root.isCornerCooling(normCorner)) return "cooling"

    var argv = Model.actionArgv(action)
    if (!argv) return "none"

    root.startCooldown(normCorner)
    root.lastTriggeredCorner = normCorner
    root.lastTriggeredAction = action
    Util.execArgv(argv)
    return "triggered:" + action
  }

  function updateCornersEnabled(flagStr) {
    var parsed = Model.parseBoolFlag(flagStr)
    if (parsed === null) return "invalid-flag"
    root.cornersActive = parsed
    root.saveConfigNow()
    return root.cornersActive ? "enabled" : "disabled"
  }

  function updateCornerAction(cornerStr, actionStr) {
    var normCorner = Model.normalizeCorner(cornerStr)
    if (!normCorner) return "invalid-corner"
    var normAction = Model.normalizeAction(actionStr)
    if (!normAction) return "invalid-action"

    var next = Model.copyCorners(root.cornerActions)
    next[normCorner] = normAction
    root.cornerActions = next
    root.saveConfigNow()
    return JSON.stringify({ corner: normCorner, action: normAction })
  }

  function updateDelay(msStr) {
    var parsed = Model.parseDelayMs(msStr)
    if (parsed === null) return "invalid-delay"
    root.dwellDelayMs = parsed
    root.saveConfigNow()
    return String(root.dwellDelayMs)
  }

  // ---------- IPC ----------
  ShellIpc {
    target: "macshell.wacos-hotcorners"

    function setEnabled(flag: string): string {
      return root.updateCornersEnabled(flag)
    }

    function setCorner(corner: string, action: string): string {
      return root.updateCornerAction(corner, action)
    }

    function setDelay(ms: string): string {
      return root.updateDelay(ms)
    }

    function status(): string {
      return JSON.stringify(root.snapshotStatus())
    }

    function trigger(corner: string): string {
      return root.executeCorner(corner, true)
    }
  }

  // ---------- Persistence ----------
  FileView {
    id: configFile
    path: root.configPath
    printErrors: false
    onLoaded: {
      root.applyConfig(Model.parseConfigJson(text()))
      root.configLoaded = true
    }
    onLoadFailed: {
      root.configLoaded = true
    }
  }

  Process {
    id: configSaveProc
    running: false
    onExited: {
      if (root.configPendingSave) {
        root.configPendingSave = false
        root.saveConfigNow()
      }
    }
  }

  // ---------- Per-corner one-shot cooldown timers (zero idle activity) ----------
  Timer {
    id: cooldownTopLeft
    interval: Model.COOLDOWN_MS
    repeat: false
    running: false
    onTriggered: root.setCornerCoolingFlag("topLeft", false)
  }
  Timer {
    id: cooldownTopRight
    interval: Model.COOLDOWN_MS
    repeat: false
    running: false
    onTriggered: root.setCornerCoolingFlag("topRight", false)
  }
  Timer {
    id: cooldownBottomLeft
    interval: Model.COOLDOWN_MS
    repeat: false
    running: false
    onTriggered: root.setCornerCoolingFlag("bottomLeft", false)
  }
  Timer {
    id: cooldownBottomRight
    interval: Model.COOLDOWN_MS
    repeat: false
    running: false
    onTriggered: root.setCornerCoolingFlag("bottomRight", false)
  }

  // ---------- Corner Overlay Window Component ----------
  component CornerTriggerWindow: PanelWindow {
    id: cornerWin

    required property var modelData
    required property string cornerId

    readonly property bool isTop: cornerId === "topLeft" || cornerId === "topRight"
    readonly property bool isLeft: cornerId === "topLeft" || cornerId === "bottomLeft"
    readonly property string cornerAction: root.actionForCorner(cornerId)
    readonly property bool dwelling: cornerHover.hovered
      && root.serviceActive
      && cornerAction !== "none"
      && !root.isCornerCooling(cornerId)

    screen: modelData
    color: "transparent"

    WlrLayershell.namespace: "wacos-hotcorners-" + cornerId
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: cornerWin.isTop
      bottom: !cornerWin.isTop
      left: cornerWin.isLeft
      right: !cornerWin.isLeft
    }

    // Window is sized for the subtle dwell glow while input mask strictly covers only the 6x6 corner strip.
    implicitWidth: Model.GLOW_SIZE_PX
    implicitHeight: Model.GLOW_SIZE_PX

    mask: Region {
      item: triggerZone
    }

    // Subtle quarter-circle liquid-glass glow emanating from the screen corner while dwelling.
    Item {
      id: glowClip
      anchors.fill: parent
      clip: true
      visible: opacity > 0
      opacity: cornerWin.dwelling ? 1.0 : 0.0
      scale: cornerWin.dwelling ? 1.0 : 0.95
      transformOrigin: cornerWin.isTop
        ? (cornerWin.isLeft ? Item.TopLeft : Item.TopRight)
        : (cornerWin.isLeft ? Item.BottomLeft : Item.BottomRight)

      Behavior on opacity {
        NumberAnimation {
          duration: Style.duration(120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: Style.duration(120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }

      Rectangle {
        width: Model.GLOW_SIZE_PX * 2
        height: Model.GLOW_SIZE_PX * 2
        radius: Model.GLOW_SIZE_PX
        x: cornerWin.isLeft ? -Model.GLOW_SIZE_PX : 0
        y: cornerWin.isTop ? -Model.GLOW_SIZE_PX : 0
        color: root.glowOuterColor
      }

      Rectangle {
        width: Math.round(Model.GLOW_SIZE_PX * 1.1)
        height: Math.round(Model.GLOW_SIZE_PX * 1.1)
        radius: Math.round(Model.GLOW_SIZE_PX * 0.55)
        x: cornerWin.isLeft ? -Math.round(Model.GLOW_SIZE_PX * 0.55) : (Model.GLOW_SIZE_PX - Math.round(Model.GLOW_SIZE_PX * 0.55))
        y: cornerWin.isTop ? -Math.round(Model.GLOW_SIZE_PX * 0.55) : (Model.GLOW_SIZE_PX - Math.round(Model.GLOW_SIZE_PX * 0.55))
        color: root.glowInnerColor
      }
    }

    // Exact 6x6 px input-masked trigger zone; HoverHandler never swallows clicks or scrolls.
    Item {
      id: triggerZone
      width: Model.TRIGGER_SIZE_PX
      height: Model.TRIGGER_SIZE_PX
      anchors.top: cornerWin.isTop ? parent.top : undefined
      anchors.bottom: cornerWin.isTop ? undefined : parent.bottom
      anchors.left: cornerWin.isLeft ? parent.left : undefined
      anchors.right: cornerWin.isLeft ? undefined : parent.right

      HoverHandler {
        id: cornerHover
        onHoveredChanged: {
          if (hovered && root.serviceActive && cornerWin.cornerAction !== "none" && !root.isCornerCooling(cornerWin.cornerId)) {
            dwellTimer.restart()
          } else {
            dwellTimer.stop()
          }
        }
      }
    }

    // One-shot dwell timer: starts ONLY on enter, stops immediately on exit. Zero idle polling.
    Timer {
      id: dwellTimer
      interval: root.dwellDelayMs
      repeat: false
      running: false
      onTriggered: {
        if (cornerHover.hovered && root.serviceActive) {
          root.executeCorner(cornerWin.cornerId, false)
        }
      }
    }

    Connections {
      target: root
      function onServiceActiveChanged() {
        if (!root.serviceActive) dwellTimer.stop()
      }
      function onDwellDelayMsChanged() {
        if (dwellTimer.running) dwellTimer.restart()
      }
    }
  }

  // ---------- Multi-monitor corner surfaces (unmapped entirely when disabled or "none") ----------
  Variants {
    model: root.isCornerMapped("topLeft") ? Quickshell.screens : []
    CornerTriggerWindow { cornerId: "topLeft" }
  }

  Variants {
    model: root.isCornerMapped("topRight") ? Quickshell.screens : []
    CornerTriggerWindow { cornerId: "topRight" }
  }

  Variants {
    model: root.isCornerMapped("bottomLeft") ? Quickshell.screens : []
    CornerTriggerWindow { cornerId: "bottomLeft" }
  }

  Variants {
    model: root.isCornerMapped("bottomRight") ? Quickshell.screens : []
    CornerTriggerWindow { cornerId: "bottomRight" }
  }
}
