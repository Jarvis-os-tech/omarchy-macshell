import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "WidgetsModel.js" as Model

Item {
  id: root

  property var shell: null
  property var manifest: null

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // State paths under ~/.local/state/wacos-widgets/
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/wacos-widgets"
  readonly property string statePath: stateDir + "/state.json"
  readonly property string notePath: stateDir + "/note.txt"
  readonly property string legacyNotePath: Quickshell.env("HOME") + "/.local/state/omarchy/macshell-note.txt"
  readonly property string tasksPath: stateDir + "/tasks.json"
  readonly property string weatherCachePath: stateDir + "/weather-cache.json"
  readonly property string weatherScriptPath: {
    var u = String(Qt.resolvedUrl("weather_fetch.py"))
    return u.indexOf("file://") === 0 ? decodeURIComponent(u.slice(7)) : u
  }

  // Persisted UI state (never collide with Item properties like state/visible/enabled/width/opacity)
  property bool widgetsVisible: true
  property string layoutPreset: "medium"
  property string dockSide: "right"
  property string clockMode: "analog"
  property bool weatherEnabled: false
  property bool noteWarmTint: true
  property var widgetOrder: Model.DEFAULT_ORDER.slice()
  property var widgetPositions: ({})
  property var enabledMap: ({
    clock: true,
    calendar: true,
    weather: true,
    rings: true,
    media: true,
    notes: true,
    tasks: true
  })
  property bool stateLoaded: false
  property bool statePendingSave: false

  // Transient UI state
  property bool galleryOpen: false
  property bool editMode: false
  property bool noteFocused: false
  property bool taskInputFocused: false
  readonly property bool isLocked: !!(root.shell && root.shell.sessionLocked)
  readonly property bool desktopShown: root.widgetsVisible && !root.isLocked
  readonly property bool needsKeyboard: root.noteFocused || root.taskInputFocused || root.editMode

  // Theme tokens (dark + light liquid glass)
  readonly property bool isDarkSurface: Util.luminance(Commons.Color.background) < 0.5
  readonly property color glassFill: Util.alpha(Commons.Color.background, root.isDarkSurface ? 0.56 : 0.72)
  readonly property color glassBorder: Util.alpha(Commons.Color.foreground, root.isDarkSurface ? 0.22 : 0.18)
  readonly property color specularTop: Qt.rgba(1, 1, 1, root.isDarkSurface ? 0.17 : 0.48)
  readonly property color inkPrimary: Commons.Color.foreground
  readonly property color inkSecondary: Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: Commons.Color.accent

  readonly property var metrics: Model.presetMetrics(root.layoutPreset)
  readonly property var visibleWidgets: {
    var out = []
    for (var i = 0; i < root.widgetOrder.length; i++) {
      var id = root.widgetOrder[i]
      if (root.isWidgetEnabled(id)) out.push(id)
    }
    return out
  }
  readonly property int activeWidgetCount: root.visibleWidgets.length

  // Clock (seconds precision only when analog clock is visible & unlocked)
  SystemClock {
    id: sysClock
    enabled: root.desktopShown && (root.isWidgetEnabled("clock") || root.isWidgetEnabled("calendar"))
    precision: (root.desktopShown && root.isWidgetEnabled("clock") && root.clockMode === "analog")
      ? SystemClock.Seconds
      : SystemClock.Minutes
  }

  // Native MPRIS media player selection (zero external polling)
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var activePlayer: Model.pickActivePlayer(root.mprisPlayers)

  // System Rings state (sampled gently only when visible, unlocked & rings enabled)
  property bool hasBattery: false
  property int batteryPercent: 0
  property string batteryStatus: ""
  property int cpuPercent: 0
  property int memoryPercent: 0
  property int diskPercent: 0
  property double lastCpuTotal: 0
  property double lastCpuIdle: 0

  // Weather state (local cache always safe; HTTPS fetch strictly opt-in)
  property var weatherData: null
  property bool weatherLoading: false
  property string weatherError: ""
  property string weatherLocation: ""

  // Quick Note state
  property string noteText: ""
  property bool noteLoaded: false
  property bool noteDirty: false
  property bool notePendingSave: false

  // Tasks state
  property var tasksList: []
  property bool tasksLoaded: false
  property bool tasksPendingSave: false

  // ---------- Helpers ----------
  function isWidgetEnabled(id) {
    return root.enabledMap && root.enabledMap[id] === true
  }

  function titleForWidget(id) {
    if (id === "clock") return strings.t("widget.clock")
    if (id === "calendar") return strings.t("widget.calendar")
    if (id === "weather") return strings.t("widget.weather")
    if (id === "rings") return strings.t("widget.rings")
    if (id === "media") return strings.t("widget.media")
    if (id === "notes") return strings.t("widget.notes")
    if (id === "tasks") return strings.t("widget.tasks")
    return id
  }

  function glyphForWidget(id) {
    if (id === "clock") return "\u{F0150}"
    if (id === "calendar") return "\u{F00ED}"
    if (id === "weather") return "\u{F0595}"
    if (id === "rings") return "\u{F0EE0}"
    if (id === "media") return "\u{F075A}"
    if (id === "notes") return "\u{F039A}"
    if (id === "tasks") return "\u{F05E0}"
    return "\u{F0570}"
  }

  function snapshotState() {
    return {
      widgetsVisible: root.widgetsVisible,
      preset: root.layoutPreset,
      side: root.dockSide,
      clockMode: root.clockMode,
      weatherEnabled: root.weatherEnabled,
      noteWarmTint: root.noteWarmTint,
      order: root.widgetOrder.slice(),
      positions: Object.assign({}, root.widgetPositions),
      enabledMap: Object.assign({}, root.enabledMap)
    }
  }

  function applyState(s) {
    var clean = Model.sanitizeState(s)
    root.widgetsVisible = clean.widgetsVisible
    root.layoutPreset = clean.preset
    root.dockSide = clean.side
    root.clockMode = clean.clockMode
    root.weatherEnabled = clean.weatherEnabled
    root.noteWarmTint = clean.noteWarmTint
    root.widgetOrder = clean.order
    root.widgetPositions = clean.positions || {}
    root.enabledMap = clean.enabledMap
  }

  function saveStateNow() {
    if (!root.stateLoaded) return
    if (stateSaveProc.running) {
      root.statePendingSave = true
      return
    }
    var payload = JSON.stringify(root.snapshotState())
    stateSaveProc.command = [
      "python3", "-c",
      "import os, sys; p, data = sys.argv[1], sys.argv[2]; os.makedirs(os.path.dirname(p), exist_ok=True); tmp = p + '.tmp'; f = open(tmp, 'w', encoding='utf-8'); f.write(data); f.close(); os.replace(tmp, p)",
      root.statePath,
      payload
    ]
    stateSaveProc.running = true
  }

  function setWidgetsVisible(flag) {
    var next = !!flag
    if (root.widgetsVisible === next) return
    root.widgetsVisible = next
    if (!next) {
      root.editMode = false
      root.noteFocused = false
      root.taskInputFocused = false
    } else if (root.isWidgetEnabled("rings")) {
      root.refreshSystemPulse()
    }
    root.saveStateNow()
  }

  function toggleGallery() { root.galleryOpen = !root.galleryOpen }
  function openGallery() { root.galleryOpen = true }
  function closeGallery() { root.galleryOpen = false }
  function toggleEdit() { root.editMode = !root.editMode }

  function setPreset(preset) {
    var p = String(preset || "").trim().toLowerCase()
    if (Model.VALID_PRESETS.indexOf(p) === -1) return false
    root.layoutPreset = p
    root.saveStateNow()
    return true
  }

  function setSide(side) {
    var s = String(side || "").trim().toLowerCase()
    if (Model.VALID_SIDES.indexOf(s) === -1) return false
    root.dockSide = s
    root.widgetPositions = {}
    root.saveStateNow()
    return true
  }

  function setWidgetPosition(id, x, y, skipSave) {
    var key = String(id || "").trim()
    if (Model.DEFAULT_ORDER.indexOf(key) === -1 && key !== "__header") return false
    var px = Number(x)
    var py = Number(y)
    if (!isFinite(px) || !isFinite(py)) return false
    var next = Object.assign({}, root.widgetPositions)
    next[key] = {
      x: Math.round(Math.max(0, Math.min(16000, px))),
      y: Math.round(Math.max(0, Math.min(16000, py)))
    }
    root.widgetPositions = next
    if (!skipSave) root.saveStateNow()
    return true
  }

  function resetPositions() {
    root.widgetPositions = {}
    root.saveStateNow()
  }

  function setClockMode(mode) {
    var m = String(mode || "").trim().toLowerCase()
    if (Model.VALID_CLOCK_MODES.indexOf(m) === -1) return false
    root.clockMode = m
    root.saveStateNow()
    return true
  }

  function toggleClockMode() {
    root.setClockMode(root.clockMode === "analog" ? "digital" : "analog")
  }

  function setNoteWarmTint(flag) {
    root.noteWarmTint = !!flag
    root.saveStateNow()
  }

  function setWeatherEnabled(flag) {
    var next = !!flag
    root.weatherEnabled = next
    root.weatherError = ""
    root.saveStateNow()
    if (next && root.desktopShown && root.isWidgetEnabled("weather")) {
      root.refreshWeather()
    }
  }

  function toggleWidget(id) {
    var key = String(id || "").trim()
    if (Model.DEFAULT_ORDER.indexOf(key) === -1) return false
    var nextMap = Object.assign({}, root.enabledMap)
    nextMap[key] = !nextMap[key]
    root.enabledMap = nextMap
    root.saveStateNow()
    if (nextMap[key] && key === "rings" && root.desktopShown) root.refreshSystemPulse()
    if (nextMap[key] && key === "weather" && root.desktopShown && root.weatherEnabled) root.refreshWeather()
    return true
  }

  function moveWidget(id, delta) {
    var list = root.widgetOrder.slice()
    var idx = list.indexOf(id)
    if (idx === -1) return
    var target = idx + delta
    if (target < 0 || target >= list.length) return
    var tmp = list[idx]
    list[idx] = list[target]
    list[target] = tmp
    root.widgetOrder = list
    root.saveStateNow()
  }

  function resetLayout() {
    root.applyState(Model.defaultState())
    root.editMode = false
    root.saveStateNow()
  }

  function refreshAll() {
    if (root.desktopShown && root.isWidgetEnabled("rings")) root.refreshSystemPulse()
    if (root.desktopShown && root.isWidgetEnabled("weather") && root.weatherEnabled) root.refreshWeather()
  }

  // ---------- System Rings ----------
  function refreshSystemPulse() {
    if (!root.desktopShown || !root.isWidgetEnabled("rings") || pulseProc.running) return
    pulseProc.running = true
  }

  function parsePulseOutput(raw) {
    var line = String(raw || "").trim()
    if (!line) return
    var parts = line.split("|")
    if (parts.length < 6) return

    var batStr = String(parts[0] || "").trim()
    var batVal = parseInt(batStr, 10)
    if (batStr.length > 0 && !isNaN(batVal)) {
      root.hasBattery = true
      root.batteryPercent = Math.max(0, Math.min(100, batVal))
      root.batteryStatus = String(parts[1] || "").trim()
    } else {
      root.hasBattery = false
      root.batteryPercent = 100
      root.batteryStatus = ""
    }

    var memVal = parseInt(String(parts[2] || "").trim(), 10)
    if (!isNaN(memVal)) root.memoryPercent = Math.max(0, Math.min(100, memVal))

    var diskVal = parseInt(String(parts[3] || "").trim(), 10)
    if (!isNaN(diskVal)) root.diskPercent = Math.max(0, Math.min(100, diskVal))

    var total = parseFloat(String(parts[4] || "").trim())
    var idle = parseFloat(String(parts[5] || "").trim())
    if (isFinite(total) && isFinite(idle)) {
      if (root.lastCpuTotal > 0 && total > root.lastCpuTotal) {
        var dt = total - root.lastCpuTotal
        var di = Math.max(0, idle - root.lastCpuIdle)
        root.cpuPercent = Math.max(0, Math.min(100, Math.round((dt - di) * 100.0 / dt)))
      }
      root.lastCpuTotal = total
      root.lastCpuIdle = idle
    }
  }

  // ---------- Weather (opt-in HTTPS) ----------
  function refreshWeather() {
    if (!root.weatherEnabled || weatherLocProc.running || weatherFetchProc.running) return
    root.weatherLoading = true
    root.weatherError = ""
    weatherLocProc.running = true
  }

  function startWeatherFetch(place) {
    var cleanPlace = Model.clampString(place || "", 64).trim()
    if (!cleanPlace) {
      root.weatherLoading = false
      root.weatherError = strings.t("weather.unavailable")
      return
    }
    root.weatherLocation = cleanPlace
    weatherFetchProc.command = ["python3", root.weatherScriptPath, root.weatherCachePath, cleanPlace]
    weatherFetchProc.running = true
  }

  // ---------- Quick Note ----------
  function queueNoteSave(newText) {
    if (!root.noteLoaded) return
    var bounded = Model.clampString(newText, Model.MAX_NOTE_LENGTH)
    if (bounded === root.noteText) return
    root.noteText = bounded
    root.noteDirty = true
    noteSaveDebounce.restart()
  }

  function clearNote() {
    root.noteText = ""
    root.noteDirty = true
    noteSaveDebounce.restart()
  }

  function saveNoteNow() {
    if (noteSaveProc.running) {
      root.notePendingSave = true
      return
    }
    noteSaveProc.command = [
      "python3", "-c",
      "import os, sys; p, data = sys.argv[1], sys.argv[2]; os.makedirs(os.path.dirname(p), exist_ok=True); tmp = p + '.tmp'; f = open(tmp, 'w', encoding='utf-8'); f.write(data); f.close(); os.replace(tmp, p)",
      root.notePath,
      root.noteText
    ]
    noteSaveProc.running = true
  }

  // ---------- Tasks ----------
  function saveTasksNow() {
    if (!root.tasksLoaded) return
    if (tasksSaveProc.running) {
      root.tasksPendingSave = true
      return
    }
    var payload = JSON.stringify({ tasks: root.tasksList })
    tasksSaveProc.command = [
      "python3", "-c",
      "import os, sys; p, data = sys.argv[1], sys.argv[2]; os.makedirs(os.path.dirname(p), exist_ok=True); tmp = p + '.tmp'; f = open(tmp, 'w', encoding='utf-8'); f.write(data); f.close(); os.replace(tmp, p)",
      root.tasksPath,
      payload
    ]
    tasksSaveProc.running = true
  }

  function addTask(rawText) {
    var clean = Model.clampString(rawText, Model.MAX_TASK_TEXT).replace(/\r|\n/g, " ").trim()
    if (!clean) return
    var next = root.tasksList.slice()
    if (next.length >= Model.MAX_TASKS) next.pop()
    next.unshift({
      id: "t" + Date.now() + "_" + Math.floor(Math.random() * 10000),
      text: clean,
      done: false,
      createdAt: Math.floor(Date.now() / 1000)
    })
    root.tasksList = next
    root.saveTasksNow()
  }

  function toggleTask(taskId) {
    var next = root.tasksList.slice()
    for (var i = 0; i < next.length; i++) {
      if (next[i] && next[i].id === taskId) {
        next[i] = Object.assign({}, next[i], { done: !next[i].done })
        root.tasksList = next
        root.saveTasksNow()
        return
      }
    }
  }

  function deleteTask(taskId) {
    var next = []
    for (var i = 0; i < root.tasksList.length; i++) {
      if (root.tasksList[i] && root.tasksList[i].id !== taskId) next.push(root.tasksList[i])
    }
    root.tasksList = next
    root.saveTasksNow()
  }

  function clearDoneTasks() {
    var next = []
    for (var i = 0; i < root.tasksList.length; i++) {
      if (root.tasksList[i] && !root.tasksList[i].done) next.push(root.tasksList[i])
    }
    root.tasksList = next
    root.saveTasksNow()
  }

  // ---------- Media Actions ----------
  function mediaPrev() {
    if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
  }
  function mediaPlayPause() {
    if (!root.activePlayer) return
    if (root.activePlayer.canTogglePlaying) root.activePlayer.togglePlaying()
    else if (root.activePlayer.isPlaying && root.activePlayer.canPause) root.activePlayer.pause()
    else if (!root.activePlayer.isPlaying && root.activePlayer.canPlay) root.activePlayer.play()
  }
  function mediaNext() {
    if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
  }

  // ---------- IPC ----------
  ShellIpc {
    target: "macshell.wacos-widgets"
    function toggle(): string {
      root.setWidgetsVisible(!root.widgetsVisible)
      return root.widgetsVisible ? "shown" : "hidden"
    }
    function show(): string {
      root.setWidgetsVisible(true)
      return "shown"
    }
    function hide(): string {
      root.setWidgetsVisible(false)
      return "hidden"
    }
    function toggleGallery(): string {
      root.toggleGallery()
      return root.galleryOpen ? "open" : "closed"
    }
    function openGallery(): string {
      root.openGallery()
      return "open"
    }
    function closeGallery(): string {
      root.closeGallery()
      return "closed"
    }
    function toggleEdit(): string {
      root.toggleEdit()
      return root.editMode ? "editing" : "done"
    }
    function setPreset(preset: string): string {
      return root.setPreset(preset) ? root.layoutPreset : "invalid"
    }
    function setSide(side: string): string {
      return root.setSide(side) ? root.dockSide : "invalid"
    }
    function setPosition(id: string, x: string, y: string): string {
      return root.setWidgetPosition(id, Number(x), Number(y), false) ? "ok" : "invalid"
    }
    function resetPositions(): string {
      root.resetPositions()
      return "ok"
    }
    function toggleWidget(id: string): string {
      return root.toggleWidget(id) ? (root.isWidgetEnabled(id) ? "on" : "off") : "invalid"
    }
    function setClockMode(mode: string): string {
      return root.setClockMode(mode) ? root.clockMode : "invalid"
    }
    function setWeatherEnabled(flag: string): string {
      var val = String(flag).toLowerCase()
      root.setWeatherEnabled(val === "1" || val === "true" || val === "yes" || val === "on")
      return root.weatherEnabled ? "enabled" : "disabled"
    }
    function refresh(): string {
      root.refreshAll()
      return "ok"
    }
    function status(): string {
      return JSON.stringify(root.snapshotState())
    }
  }

  // ---------- File Views & Processes ----------
  FileView {
    id: stateFile
    path: root.statePath
    printErrors: false
    onLoaded: {
      root.applyState(Model.parseStateJson(text()))
      root.stateLoaded = true
      if (root.desktopShown && root.isWidgetEnabled("rings")) root.refreshSystemPulse()
      if (root.desktopShown && root.isWidgetEnabled("weather") && root.weatherEnabled) root.refreshWeather()
    }
    onLoadFailed: {
      root.stateLoaded = true
      if (root.desktopShown && root.isWidgetEnabled("rings")) root.refreshSystemPulse()
    }
  }

  Process {
    id: stateSaveProc
    running: false
    onExited: {
      if (root.statePendingSave) {
        root.statePendingSave = false
        root.saveStateNow()
      }
    }
  }

  FileView {
    id: noteFile
    path: root.notePath
    printErrors: false
    onLoaded: {
      if (!root.noteDirty) {
        root.noteText = Model.clampString(text(), Model.MAX_NOTE_LENGTH)
        root.noteLoaded = true
      }
    }
    onLoadFailed: {
      // Fallback: check legacy path once without deleting it
      legacyNoteFile.path = root.legacyNotePath
    }
  }

  FileView {
    id: legacyNoteFile
    path: ""
    printErrors: false
    onLoaded: {
      if (!root.noteLoaded && !root.noteDirty) {
        root.noteText = Model.clampString(text(), Model.MAX_NOTE_LENGTH)
        root.noteLoaded = true
      }
    }
    onLoadFailed: {
      root.noteLoaded = true
    }
  }

  Timer {
    id: noteSaveDebounce
    interval: 600
    repeat: false
    onTriggered: root.saveNoteNow()
  }

  Process {
    id: noteSaveProc
    running: false
    onExited: (exitCode) => {
      if (exitCode === 0) {
        root.noteDirty = false
        if (root.notePendingSave) {
          root.notePendingSave = false
          root.saveNoteNow()
        }
      }
    }
  }

  FileView {
    id: tasksFile
    path: root.tasksPath
    printErrors: false
    onLoaded: {
      root.tasksList = Model.parseTasksJson(text())
      root.tasksLoaded = true
    }
    onLoadFailed: {
      root.tasksLoaded = true
    }
  }

  Process {
    id: tasksSaveProc
    running: false
    onExited: {
      if (root.tasksPendingSave) {
        root.tasksPendingSave = false
        root.saveTasksNow()
      }
    }
  }

  FileView {
    id: weatherCacheFile
    path: root.weatherCachePath
    printErrors: false
    onLoaded: {
      var parsed = Model.parseWeatherCache(text())
      if (parsed) root.weatherData = parsed
    }
  }

  Process {
    id: weatherLocProc
    running: false
    command: ["omarchy-weather-location"]
    stdout: StdioCollector {
      onStreamFinished: root.startWeatherFetch(String(text || "").trim())
    }
    onExited: (exitCode) => {
      if (exitCode !== 0 && !weatherFetchProc.running) {
        root.weatherLoading = false
        root.weatherError = strings.t("weather.unavailable")
      }
    }
  }

  Process {
    id: weatherFetchProc
    running: false
    stdout: StdioCollector {
      onStreamFinished: {
        var parsed = Model.parseWeatherCache(String(text || ""))
        if (parsed) {
          root.weatherData = parsed
          root.weatherError = ""
        } else {
          root.weatherError = strings.t("weather.unavailable")
        }
      }
    }
    onExited: (exitCode) => {
      root.weatherLoading = false
      if (exitCode !== 0 && !root.weatherData) {
        root.weatherError = strings.t("weather.unavailable")
      }
    }
  }

  Process {
    id: pulseProc
    running: false
    command: [
      "sh", "-c",
      "bat=''; st=''; for d in /sys/class/power_supply/BAT*; do [ -r \"$d/capacity\" ] && bat=$(cat \"$d/capacity\") && st=$(cat \"$d/status\" 2>/dev/null) && break; done; " +
      "mem=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{if(t>0) printf \"%d\", (t-a)*100/t; else print 0}' /proc/meminfo); " +
      "dsk=$(df -P / | awk 'NR==2{gsub(/%/,\"\",$5); print $5+0}'); " +
      "cpu=$(awk '/^cpu /{t=$2+$3+$4+$5+$6+$7+$8; i=$5+$6; print t\"|\"i; exit}' /proc/stat); " +
      "printf '%s|%s|%s|%s|%s\\n' \"$bat\" \"$st\" \"$mem\" \"$dsk\" \"$cpu\""
    ]
    stdout: StdioCollector {
      onStreamFinished: root.parsePulseOutput(text)
    }
  }

  // Gentle intervals; completely paused when hidden, locked, or widget disabled
  Timer {
    id: pulseTimer
    interval: 15000
    repeat: true
    running: root.desktopShown && root.isWidgetEnabled("rings")
    onTriggered: root.refreshSystemPulse()
  }

  Timer {
    id: weatherTimer
    interval: 1800000
    repeat: true
    running: root.desktopShown && root.isWidgetEnabled("weather") && root.weatherEnabled
    onTriggered: root.refreshWeather()
  }

  onDesktopShownChanged: {
    if (root.desktopShown) {
      if (root.isWidgetEnabled("rings")) root.refreshSystemPulse()
      if (root.isWidgetEnabled("weather") && root.weatherEnabled && !root.weatherData) root.refreshWeather()
    } else {
      root.noteFocused = false
      root.taskInputFocused = false
    }
  }

  // ---------- Widget Gallery / Edit Overlay ----------
  GalleryOverlay {
    themeRoot: root
    strings: strings
    shown: root.galleryOpen && !root.isLocked
  }

  // ---------- Desktop Widgets Canvas (multi-monitor, free drag anywhere, Bottom layer) ----------
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: widgetWindow
      required property var modelData
      screen: modelData
      visible: root.desktopShown

      color: "transparent"
      WlrLayershell.namespace: "wacos-widgets"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: root.needsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Ignore

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      readonly property int screenW: screen ? screen.width : 1280
      readonly property int screenH: screen ? screen.height : 720
      readonly property int cardW: Style.space(root.metrics.width || 288)
      readonly property int cardGap: Style.space(root.metrics.gap || 10)
      readonly property int topClearance: Style.space(42)
      readonly property int edgeMargin: Style.space(18)
      readonly property var estHeights: ({
        clock: Style.space(root.metrics.clockDial ? root.metrics.clockDial + 56 : 148),
        calendar: Style.space(root.metrics.calCellH ? root.metrics.calCellH * 7 + 72 : 218),
        weather: Style.space(132),
        rings: Style.space(root.metrics.ringSize ? root.metrics.ringSize + 68 : 122),
        media: Style.space(118),
        notes: Style.space(root.metrics.noteHeight ? root.metrics.noteHeight + 56 : 128),
        tasks: Style.space(root.metrics.tasksMaxHeight ? root.metrics.tasksMaxHeight + 70 : 206)
      })

      property string dragWidgetId: ""
      property real dragStartSceneX: 0
      property real dragStartSceneY: 0
      property real dragStartCardX: 0
      property real dragStartCardY: 0
      property var cardItems: ({})
      property int cardItemsRevision: 0

      function registerCard(id, item) {
        var next = Object.assign({}, widgetWindow.cardItems)
        if (item) next[id] = item
        else delete next[id]
        widgetWindow.cardItems = next
        widgetWindow.cardItemsRevision += 1
      }

      function cardItemFor(id) {
        var _rev = widgetWindow.cardItemsRevision
        return widgetWindow.cardItems[id] || null
      }

      function resolvedPos(id, itemW, itemH) {
        var saved = root.widgetPositions ? root.widgetPositions[id] : null
        if (saved && isFinite(saved.x) && isFinite(saved.y)) {
          return Model.clampPosition(saved.x, saved.y, widgetWindow.screenW, widgetWindow.screenH, itemW, itemH, widgetWindow.topClearance, 8)
        }
        return Model.defaultCardPosition(
          id,
          root.visibleWidgets,
          root.dockSide,
          widgetWindow.screenW,
          widgetWindow.screenH,
          widgetWindow.cardW,
          widgetWindow.cardGap,
          widgetWindow.topClearance + headerStrip.implicitHeight + Style.space(8),
          widgetWindow.edgeMargin,
          widgetWindow.estHeights
        )
      }

      function resolvedHeaderPos() {
        var saved = root.widgetPositions ? root.widgetPositions["__header"] : null
        if (saved && isFinite(saved.x) && isFinite(saved.y)) {
          return Model.clampPosition(saved.x, saved.y, widgetWindow.screenW, widgetWindow.screenH, headerStrip.implicitWidth, headerStrip.implicitHeight, widgetWindow.topClearance, 8)
        }
        var defX = root.dockSide === "left"
          ? widgetWindow.edgeMargin
          : Math.max(8, widgetWindow.screenW - headerStrip.implicitWidth - widgetWindow.edgeMargin)
        return Model.clampPosition(defX, widgetWindow.topClearance, widgetWindow.screenW, widgetWindow.screenH, headerStrip.implicitWidth, headerStrip.implicitHeight, widgetWindow.topClearance, 8)
      }

      function beginDrag(id, sceneX, sceneY, curX, curY) {
        widgetWindow.dragWidgetId = id
        widgetWindow.dragStartSceneX = sceneX
        widgetWindow.dragStartSceneY = sceneY
        widgetWindow.dragStartCardX = curX
        widgetWindow.dragStartCardY = curY
      }

      function updateDrag(id, sceneX, sceneY, itemW, itemH) {
        if (widgetWindow.dragWidgetId !== id) return
        var nx = widgetWindow.dragStartCardX + (sceneX - widgetWindow.dragStartSceneX)
        var ny = widgetWindow.dragStartCardY + (sceneY - widgetWindow.dragStartSceneY)
        var clamped = Model.clampPosition(nx, ny, widgetWindow.screenW, widgetWindow.screenH, itemW, itemH, widgetWindow.topClearance, 8)
        root.setWidgetPosition(id, clamped.x, clamped.y, true)
      }

      function endDrag(id) {
        if (widgetWindow.dragWidgetId !== id) return
        widgetWindow.dragWidgetId = ""
        root.saveStateNow()
      }

      // Click-through everywhere except the floating header pill and each visible widget card
      mask: Region {
        Region { item: widgetWindow.dragWidgetId.length > 0 ? dragCatcher : null }
        Region { item: headerStrip }
        Region { item: widgetWindow.cardItemFor("clock") }
        Region { item: widgetWindow.cardItemFor("calendar") }
        Region { item: widgetWindow.cardItemFor("weather") }
        Region { item: widgetWindow.cardItemFor("rings") }
        Region { item: widgetWindow.cardItemFor("media") }
        Region { item: widgetWindow.cardItemFor("notes") }
        Region { item: widgetWindow.cardItemFor("tasks") }
      }

      Item {
        id: dragCatcher
        anchors.fill: parent
      }

      // Free-positioned widget cards
      Repeater {
        model: root.visibleWidgets

        GlassCard {
          id: cardSlot
          required property string modelData
          required property int index

          readonly property var pos: widgetWindow.resolvedPos(cardSlot.modelData, cardSlot.width, cardSlot.height)
          readonly property bool isBeingDragged: widgetWindow.dragWidgetId === cardSlot.modelData

          x: cardSlot.pos.x
          y: cardSlot.pos.y
          width: widgetWindow.cardW
          z: cardSlot.isBeingDragged ? 50 : (cardSlot.index + 1)

          themeRoot: root
          strings: strings
          widgetId: cardSlot.modelData
          widgetTitle: root.titleForWidget(cardSlot.modelData)
          headerGlyph: root.glyphForWidget(cardSlot.modelData)
          editMode: root.editMode
          isDragging: cardSlot.isBeingDragged
          warmTint: cardSlot.modelData === "notes" && root.noteWarmTint
          canMoveUp: root.widgetOrder.indexOf(cardSlot.modelData) > 0
          canMoveDown: root.widgetOrder.indexOf(cardSlot.modelData) < root.widgetOrder.length - 1
          cardRadius: Style.space(root.metrics.radius || 22)
          contentPadding: Style.space(root.metrics.pad || 12)

          Component.onCompleted: widgetWindow.registerCard(cardSlot.modelData, cardSlot)
          Component.onDestruction: widgetWindow.registerCard(cardSlot.modelData, null)

          onMoveUpRequested: (id) => root.moveWidget(id, -1)
          onMoveDownRequested: (id) => root.moveWidget(id, 1)
          onHideRequested: (id) => root.toggleWidget(id)
          onDragStarted: (id, sx, sy) => widgetWindow.beginDrag(id, sx, sy, cardSlot.x, cardSlot.y)
          onDragMoved: (id, sx, sy) => widgetWindow.updateDrag(id, sx, sy, cardSlot.width, cardSlot.height)
          onDragFinished: (id) => widgetWindow.endDrag(id)

          Loader {
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            sourceComponent: {
              if (cardSlot.modelData === "clock") return clockComp
              if (cardSlot.modelData === "calendar") return calendarComp
              if (cardSlot.modelData === "weather") return weatherComp
              if (cardSlot.modelData === "rings") return ringsComp
              if (cardSlot.modelData === "media") return mediaComp
              if (cardSlot.modelData === "notes") return notesComp
              if (cardSlot.modelData === "tasks") return tasksComp
              return null
            }
          }
        }
      }

      // Subtle floating header strip (Drag pill + Edit & Gallery buttons)
      Rectangle {
        id: headerStrip
        readonly property var pos: widgetWindow.resolvedHeaderPos()
        x: headerStrip.pos.x
        y: headerStrip.pos.y
        z: widgetWindow.dragWidgetId === "__header" ? 60 : 40
        implicitWidth: stripRow.implicitWidth + Style.space(10)
        implicitHeight: Style.space(24)
        radius: height / 2
        color: Util.alpha(Commons.Color.background, root.isDarkSurface ? 0.50 : 0.68)
        border.width: 1
        border.color: Util.alpha(Commons.Color.foreground, (root.editMode || widgetWindow.dragWidgetId === "__header") ? 0.45 : 0.16)
        opacity: (stripHover.hovered || root.editMode || widgetWindow.dragWidgetId.length > 0 || root.activeWidgetCount === 0) ? 1.0 : 0.48

        HoverHandler {
          id: stripHover
        }

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
        }

        RowLayout {
          id: stripRow
          anchors.centerIn: parent
          spacing: Style.space(4)

          // Drag handle for the floating pill itself
          Item {
            width: Style.space(14)
            height: Style.space(18)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "\u{F01DB}"
              color: widgetWindow.dragWidgetId === "__header" ? root.accentColor : root.inkSecondary
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              preventStealing: true
              cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
              onPressed: (mouse) => {
                var pt = mapToItem(null, mouse.x, mouse.y)
                widgetWindow.beginDrag("__header", pt.x, pt.y, headerStrip.x, headerStrip.y)
              }
              onPositionChanged: (mouse) => {
                if (!pressed) return
                var pt = mapToItem(null, mouse.x, mouse.y)
                widgetWindow.updateDrag("__header", pt.x, pt.y, headerStrip.width, headerStrip.height)
              }
              onReleased: widgetWindow.endDrag("__header")
              onCanceled: widgetWindow.endDrag("__header")
            }
          }

          // Edit mode button
          Rectangle {
            implicitWidth: editLabel.implicitWidth + Style.space(12)
            implicitHeight: Style.space(18)
            radius: height / 2
            color: root.editMode
              ? Util.alpha(root.accentColor, 0.85)
              : (editBtnM.containsMouse ? Util.alpha(root.inkPrimary, 0.14) : "transparent")

            Text {
              id: editLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.editMode ? ("\u{F012C} " + strings.t("plugin.done")) : ("\u{F03EB} " + strings.t("plugin.edit"))
              color: root.editMode ? Commons.Color.background : root.inkPrimary
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: Font.Medium
            }

            MouseArea {
              id: editBtnM
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.toggleEdit()
            }
          }

          // Gallery button
          Rectangle {
            width: Style.space(18)
            height: Style.space(18)
            radius: height / 2
            color: galBtnM.containsMouse ? Util.alpha(root.accentColor, 0.25) : "transparent"

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "\u{F0570}"
              color: galBtnM.containsMouse ? root.accentColor : root.inkPrimary
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: galBtnM
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openGallery()
            }
          }
        }
      }
    }
  }

  // ---------- Widget Component Factories ----------
  Component {
    id: clockComp
    ClockWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      currentDate: sysClock.date
      clockMode: root.clockMode
      onToggleClockMode: root.toggleClockMode()
    }
  }

  Component {
    id: calendarComp
    CalendarWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      currentDate: sysClock.date
    }
  }

  Component {
    id: weatherComp
    WeatherWidget {
      themeRoot: root
      strings: strings
      weatherData: root.weatherData
      weatherEnabled: root.weatherEnabled
      weatherLoading: root.weatherLoading
      weatherError: root.weatherError
      onToggleWeatherEnabled: root.setWeatherEnabled(!root.weatherEnabled)
      onRefreshWeatherRequested: root.refreshWeather()
    }
  }

  Component {
    id: ringsComp
    RingsWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      hasBattery: root.hasBattery
      batteryPercent: root.batteryPercent
      batteryStatus: root.batteryStatus
      cpuPercent: root.cpuPercent
      memoryPercent: root.memoryPercent
      diskPercent: root.diskPercent
    }
  }

  Component {
    id: mediaComp
    MediaWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      activePlayer: root.activePlayer
      onPreviousRequested: root.mediaPrev()
      onPlayPauseRequested: root.mediaPlayPause()
      onNextRequested: root.mediaNext()
    }
  }

  Component {
    id: notesComp
    QuickNoteWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      noteText: root.noteText
      noteDirty: root.noteDirty
      onNoteEdited: (newText) => root.queueNoteSave(newText)
      onNoteFocusChanged: (hasFocus) => root.noteFocused = hasFocus
      onClearNoteRequested: root.clearNote()
    }
  }

  Component {
    id: tasksComp
    TasksWidget {
      themeRoot: root
      strings: strings
      metrics: root.metrics
      tasks: root.tasksList
      onAddTaskRequested: (taskText) => root.addTask(taskText)
      onToggleTaskRequested: (taskId) => root.toggleTask(taskId)
      onDeleteTaskRequested: (taskId) => root.deleteTask(taskId)
      onClearDoneRequested: root.clearDoneTasks()
      onInputFocusChanged: (hasFocus) => root.taskInputFocused = hasFocus
    }
  }
}
