import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ControlModel.js" as Model

BarWidget {
  id: root
  moduleName: "macshell.wacos-control-center"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Public preview / IPC properties (no collisions with QML Item properties)
  property bool popupOpen: false
  property string activeView: "main"

  // Live hardware/system states
  property bool wifiRadioOn: true
  property bool wifiConnected: false
  property string wifiSsid: ""
  property string wifiIp: ""
  property string wifiBand: ""
  property int wifiSignal: 0
  property var wifiNetworks: []
  property bool wifiScanning: false
  property bool ethernetConnected: false

  property bool btFallbackOn: false
  property bool dndActive: false
  property string focusMode: "off"
  property string focusUntilLabel: ""
  property bool animationsActive: true
  property bool nightShiftActive: false
  property bool mirrorActive: false
  property bool hasExternalMonitor: false
  property string layoutMode: "dwindle"
  property string themeMode: "dark"
  property string currentThemeName: ""
  property bool screenRecording: false
  property bool audioFallbackMuted: false
  property real audioFallbackLevel: 0.5
  property real brightnessLevel: 0.5
  property bool brightnessSupported: true
  property string batteryDetailLine: ""
  property string activePowerProfile: "balanced"
  property var powerProfiles: []
  property var moduleConfig: Model.defaultConfig()
  property bool configLoaded: false
  property string statusNotice: ""

  // Theme-adaptive Tahoe/Sequoia liquid glass palette tokens
  readonly property color panelText: Commons.Color.popups.text
  readonly property color panelAccent: Commons.Color.accent
  readonly property color panelBg: Commons.Color.popups.background
  readonly property bool isLightSurface: Util.luminance(panelBg) > 0.55
  readonly property color bentoFill: isLightSurface
    ? Qt.rgba(1, 1, 1, 0.52)
    : Qt.rgba(1, 1, 1, 0.085)
  readonly property color bentoHoverFill: isLightSurface
    ? Qt.rgba(1, 1, 1, 0.72)
    : Qt.rgba(1, 1, 1, 0.14)
  readonly property color bentoBorder: isLightSurface
    ? Qt.rgba(0, 0, 0, 0.11)
    : Qt.rgba(1, 1, 1, 0.14)
  readonly property color glassSheen: isLightSurface
    ? Qt.rgba(1, 1, 1, 0.65)
    : Qt.rgba(1, 1, 1, 0.18)
  readonly property color circleIdleFill: isLightSurface
    ? Qt.rgba(0, 0, 0, 0.08)
    : Qt.rgba(1, 1, 1, 0.14)
  readonly property color subTextColor: Util.alpha(panelText, isLightSurface ? 0.66 : 0.68)
  readonly property color indigoAccent: "#5e5ce6"
  readonly property color amberAccent: "#ff9f0a"
  readonly property color recordRed: "#ff453a"
  readonly property int cardRadius: Style.cornerRadius > 0 ? Math.max(Style.space(12), Math.min(Style.space(18), Style.cornerRadius + 2)) : Style.space(12)
  readonly property int chipRadius: Math.max(Style.space(8), Math.round(cardRadius * 0.72))

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/wacos-control-center"
  readonly property string configPath: stateDir + "/config.json"

  // Native Quickshell reactive Bluetooth
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btActive: btAdapter ? !!btAdapter.enabled : btFallbackOn
  readonly property var btDevicesRaw: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var btPairedDevices: {
    var list = root.btDevicesRaw || []
    var out = []
    for (var i = 0; i < list.length; i++) {
      var d = list[i]
      if (!d) continue
      if (d.paired || d.bonded || d.trusted || d.connected) out.push(d)
    }
    out.sort(function(a, b) {
      if (!!a.connected !== !!b.connected) return a.connected ? -1 : 1
      return Model.btDeviceLabel(a, "").localeCompare(Model.btDeviceLabel(b, ""))
    })
    return out
  }
  readonly property int btConnectedCount: {
    var count = 0
    for (var i = 0; i < btPairedDevices.length; i++) {
      if (btPairedDevices[i] && btPairedDevices[i].connected) count++
    }
    return count
  }
  readonly property string btSubtitle: {
    if (!root.btActive) return strings.t("bluetooth.off")
    if (root.btConnectedCount > 0) {
      for (var i = 0; i < btPairedDevices.length; i++) {
        if (btPairedDevices[i] && btPairedDevices[i].connected) {
          return Model.btDeviceLabel(btPairedDevices[i], strings.t("connected"))
        }
      }
    }
    return strings.t("bluetooth.on")
  }

  // Native Quickshell reactive Networking hint
  readonly property bool effectiveWifiOn: (typeof Networking.wifiEnabled === "boolean") ? Networking.wifiEnabled : root.wifiRadioOn
  readonly property bool airplaneActive: !root.effectiveWifiOn && !root.btActive
  readonly property string wifiSubtitle: {
    if (!root.effectiveWifiOn) return strings.t("wifi.off")
    if (root.wifiConnected && root.wifiSsid) return root.wifiSsid
    return strings.t("notConnected")
  }

  // Native Quickshell reactive PipeWire Audio
  readonly property var defaultSink: Pipewire.defaultAudioSink
  readonly property var allPwNodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var pwNodeNames: {
    var names = []
    for (var i = 0; i < allPwNodes.length; i++) {
      if (allPwNodes[i] && allPwNodes[i].name) names.push(String(allPwNodes[i].name))
    }
    return names
  }
  readonly property var outputSinks: {
    var list = []
    for (var i = 0; i < allPwNodes.length; i++) {
      var n = allPwNodes[i]
      if (!n || !n.isSink || n.isStream) continue
      if (Commons.AudioNodes.platformHides(n.name, pwNodeNames)) continue
      list.push(n)
    }
    return list
  }
  readonly property real audioLevel: {
    if (defaultSink && defaultSink.audio && isFinite(defaultSink.audio.volume)) {
      return Math.max(0, Math.min(1, Number(defaultSink.audio.volume)))
    }
    return root.audioFallbackLevel
  }
  readonly property bool audioMuted: {
    if (defaultSink && defaultSink.audio) return !!defaultSink.audio.muted
    return root.audioFallbackMuted
  }
  readonly property string activeSinkName: Model.sinkLabel(defaultSink, strings.t("sound.output"))

  // Native Quickshell reactive MPRIS Media
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var activePlayer: {
    var list = root.mprisPlayers || []
    var fallback = null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      if (p.isPlaying) return p
      if (!fallback && (p.trackTitle || p.trackArtist || p.canTogglePlaying || p.canPlay || p.canPause)) {
        fallback = p
      }
    }
    return fallback
  }
  readonly property bool hasMedia: activePlayer !== null && !!(activePlayer.trackTitle || activePlayer.trackArtist)
  readonly property string mediaTitle: activePlayer && activePlayer.trackTitle ? Model.clampString(activePlayer.trackTitle, 80) : ""
  readonly property string mediaArtist: activePlayer && activePlayer.trackArtist ? Model.clampString(activePlayer.trackArtist, 80) : ""
  readonly property string mediaAlbum: activePlayer && activePlayer.trackAlbum ? Model.clampString(activePlayer.trackAlbum, 60) : ""
  readonly property string mediaArtUrl: popup.visible && activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""
  readonly property bool mediaPlaying: activePlayer ? !!activePlayer.isPlaying : false
  readonly property bool mediaCanPrev: activePlayer ? !!activePlayer.canGoPrevious : false
  readonly property bool mediaCanNext: activePlayer ? !!activePlayer.canGoNext : false
  readonly property bool mediaCanToggle: activePlayer ? !!(activePlayer.canTogglePlaying || activePlayer.canPlay || activePlayer.canPause) : false

  // Native Quickshell reactive UPower Battery
  readonly property var batteryDevice: UPower.displayDevice
  readonly property bool batteryPresent: !!(batteryDevice && batteryDevice.isPresent)
  readonly property int batteryPercent: batteryPresent ? Math.max(0, Math.min(100, Math.round((Number(batteryDevice.percentage) || 0) * 100))) : 100
  readonly property bool batteryCharging: batteryPresent && (batteryDevice.state === UPowerDeviceState.Charging || batteryDevice.state === UPowerDeviceState.PendingCharge)
  readonly property bool batteryFull: batteryPresent && batteryDevice.state === UPowerDeviceState.FullyCharged
  readonly property string batteryStatusLabel: {
    if (!root.batteryPresent) return strings.t("battery.desktop")
    if (root.batteryFull) return strings.t("battery.full")
    if (root.batteryCharging) return strings.t("battery.charging")
    return strings.t("battery.discharging")
  }

  readonly property string focusStatusLabel: {
    if (!root.dndActive) return strings.t("focus.off")
    if (root.focusMode === "hour" && root.focusUntilLabel) return strings.t("focus.untilTime").arg(root.focusUntilLabel)
    if (root.focusMode === "evening" && root.focusUntilLabel) return strings.t("focus.untilTime").arg(root.focusUntilLabel)
    return strings.t("focus.dnd")
  }

  readonly property string layoutLabel: {
    if (root.layoutMode === "floating") return strings.t("stage.floating")
    if (root.layoutMode === "scrolling") return strings.t("stage.scrolling")
    return strings.t("stage.tiling")
  }

  function moduleShown(id) {
    if (!root.moduleConfig || !root.moduleConfig.modules) return true
    return root.moduleConfig.modules[id] !== false
  }

  function setModuleShown(id, shown) {
    var next = Model.parseConfig(Model.serializeConfig(root.moduleConfig))
    if (next.modules.hasOwnProperty(id)) {
      next.modules[id] = !!shown
    }
    root.moduleConfig = next
    saveConfig(next)
  }

  function resetModuleConfig() {
    var next = Model.defaultConfig()
    next.lastDarkTheme = root.moduleConfig.lastDarkTheme
    next.lastLightTheme = root.moduleConfig.lastLightTheme
    root.moduleConfig = next
    saveConfig(next)
  }

  function saveConfig(cfg) {
    var payload = Model.serializeConfig(cfg)
    Util.execArgv([
      "sh", "-c",
      'mkdir -p -- "$1" && printf "%s" "$3" > "$2"',
      "wacos-cc-save",
      root.stateDir,
      root.configPath,
      payload
    ])
  }

  function close() {
    root.popupOpen = false
    root.statusNotice = ""
  }

  function open() {
    root.activeView = "main"
    root.statusNotice = ""
    root.popupOpen = true
  }

  function toggle() {
    if (root.popupOpen) root.close()
    else root.open()
  }

  function navigateTo(viewName) {
    var target = Model.normalizeView(viewName)
    root.statusNotice = ""
    root.activeView = target
    if (target === "wifi") refreshWifi()
    else if (target === "battery") refreshBattery()
    else if (target === "display" || target === "main") refreshStatus()
  }

  function goBack() {
    root.statusNotice = ""
    root.activeView = "main"
  }

  function refreshStatus() {
    if (!statusProbe.running) statusProbe.running = true
    if (!wifiStatusProbe.running) wifiStatusProbe.running = true
  }

  function refreshWifi() {
    if (!wifiStatusProbe.running) wifiStatusProbe.running = true
    if (root.effectiveWifiOn && !wifiListProbe.running) {
      root.wifiScanning = true
      wifiListProbe.running = true
    }
  }

  function refreshBattery() {
    if (!batteryProbe.running) batteryProbe.running = true
  }

  function applyStatusProbe(rawText) {
    var map = Model.parseStatusProbe(rawText)
    if (map.wifi !== undefined) root.wifiRadioOn = (map.wifi === "enabled")
    if (map.bt !== undefined) root.btFallbackOn = (map.bt === "yes")
    if (map.vol !== undefined) {
      root.audioFallbackMuted = map.vol.indexOf("MUTED") >= 0
      var mv = map.vol.match(/([0-9]+(?:\.[0-9]+)?)/)
      if (mv) {
        var v = parseFloat(mv[1])
        if (isFinite(v)) root.audioFallbackLevel = Math.max(0, Math.min(1, v))
      }
    }
    if (map.bri !== undefined) {
      if (map.bri === "") {
        root.brightnessSupported = false
      } else {
        var b = parseFloat(map.bri)
        if (isFinite(b)) {
          root.brightnessSupported = true
          root.brightnessLevel = Math.max(0.01, Math.min(1, b / 100))
        }
      }
    }
    if (map.dnd !== undefined) {
      var dndOn = (map.dnd === "on" || map.dnd === "true" || map.dnd === "1")
      root.dndActive = dndOn
      if (!dndOn) {
        root.focusMode = "off"
        root.focusUntilLabel = ""
        focusExpiryTimer.stop()
      } else if (root.focusMode === "off") {
        root.focusMode = "dnd"
      }
    }
    if (map.anim_off !== undefined) root.animationsActive = (map.anim_off !== "1")
    if (map.night !== undefined) root.nightShiftActive = (map.night === "true" || map.night === "1")
    if (map.layout !== undefined && map.layout !== "") root.layoutMode = map.layout
    if (map.mirror !== undefined) root.mirrorActive = (map.mirror === "1")
    if (map.ext_mon !== undefined) root.hasExternalMonitor = (map.ext_mon === "1")
    if (map.eth !== undefined) root.ethernetConnected = (map.eth === "1")
    if (map.rec !== undefined) root.screenRecording = (map.rec === "1")
    if (map.theme_mode !== undefined && (map.theme_mode === "dark" || map.theme_mode === "light")) {
      root.themeMode = map.theme_mode
    }
    if (map.theme_name !== undefined && map.theme_name !== "") {
      var cleanName = Model.sanitizeThemeName(map.theme_name, "")
      if (cleanName) {
        root.currentThemeName = cleanName
        var updated = false
        var nextCfg = Model.parseConfig(Model.serializeConfig(root.moduleConfig))
        if (root.themeMode === "dark" && nextCfg.lastDarkTheme !== cleanName) {
          nextCfg.lastDarkTheme = cleanName
          updated = true
        } else if (root.themeMode === "light" && nextCfg.lastLightTheme !== cleanName) {
          nextCfg.lastLightTheme = cleanName
          updated = true
        }
        if (updated) {
          root.moduleConfig = nextCfg
          saveConfig(nextCfg)
        }
      }
    }
  }

  // Safe command actions (NO shell interpolation of untrusted values)
  function toggleWifi() {
    var next = !root.effectiveWifiOn
    root.wifiRadioOn = next
    Util.execArgv(["omarchy-network-wifi", next ? "on" : "off"])
    if (next && root.activeView === "wifi") {
      root.wifiScanning = true
      delayedWifiRefresh.restart()
    }
  }

  function connectWifi(ssid) {
    var clean = String(ssid || "").trim()
    if (!clean) return
    root.statusNotice = strings.t("connecting")
    Util.execArgv(["omarchy-network-wifi", "connect", clean])
    delayedStatusRefresh.restart()
  }

  function disconnectWifi() {
    Util.execArgv(["omarchy-network-wifi", "disconnect"])
    root.wifiConnected = false
    root.wifiSsid = ""
    delayedStatusRefresh.restart()
  }

  function toggleBluetooth() {
    var next = !root.btActive
    root.btFallbackOn = next
    Util.execArgv(["omarchy-bluetooth-power", next ? "on" : "off"])
  }

  function toggleBluetoothDevice(device) {
    if (!device || !device.address) return
    var addr = String(device.address)
    if (!/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(addr)) return
    var action = device.connected ? "disconnect" : "connect"
    Util.execArgv(["omarchy-bluetooth-device", action, addr])
  }

  function toggleAirplane() {
    var nextOff = !root.airplaneActive
    root.wifiRadioOn = !nextOff
    root.btFallbackOn = !nextOff
    Util.execArgv(["omarchy-network-wifi", nextOff ? "off" : "on"])
    Util.execArgv(["omarchy-bluetooth-power", nextOff ? "off" : "on"])
  }

  function setDndState(enabledFlag, modeKey, durationMs) {
    root.dndActive = !!enabledFlag
    root.focusMode = enabledFlag ? (modeKey || "dnd") : "off"
    focusExpiryTimer.stop()
    if (enabledFlag && durationMs && durationMs > 0) {
      var target = new Date(Date.now() + durationMs)
      root.focusUntilLabel = Model.formatClockHHMM(target)
      focusExpiryTimer.interval = Math.max(1000, Math.min(86400000, Math.round(durationMs)))
      focusExpiryTimer.restart()
    } else {
      root.focusUntilLabel = ""
    }
    Util.execArgv(["omarchy-shell", "notifications", "setDnd", enabledFlag ? "on" : "off"])
    Util.execArgv(["omarchy-shell", "-q", "omarchy.indicators", "refresh"])
  }

  function toggleDnd() {
    setDndState(!root.dndActive, "dnd", 0)
  }

  function activateFocusForHour() {
    setDndState(true, "hour", 3600000)
  }

  function activateFocusUntilEvening() {
    var now = new Date()
    var target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 19, 0, 0, 0)
    if (target.getTime() <= now.getTime()) {
      target = new Date(now.getTime() + 4 * 3600000)
    }
    setDndState(true, "evening", target.getTime() - now.getTime())
  }

  function toggleAppearance() {
    var target = Model.resolveAppearanceTarget(
      root.currentThemeName,
      root.themeMode,
      root.moduleConfig.lastDarkTheme,
      root.moduleConfig.lastLightTheme
    )
    root.themeMode = target.themeMode
    root.currentThemeName = target.themeName
    Util.execArgv(["omarchy-theme-set", target.themeName])
  }

  function cycleLayoutMode() {
    var next = root.layoutMode === "dwindle" ? "floating" : "dwindle"
    root.layoutMode = next
    Util.execArgv(["omarchy-hyprland-workspace-layout-toggle", next])
  }

  function toggleAnimations() {
    var next = !root.animationsActive
    root.animationsActive = next
    Util.execArgv(["omarchy-toggle-animations", next ? "on" : "off"])
  }

  function toggleNightShift() {
    root.nightShiftActive = !root.nightShiftActive
    Util.execArgv(["omarchy-toggle-nightlight"])
  }

  function toggleMirror() {
    if (!root.hasExternalMonitor && !root.mirrorActive) {
      root.statusNotice = strings.t("display.mirrorNoExt")
      return
    }
    root.mirrorActive = !root.mirrorActive
    Util.execArgv(["omarchy-hyprland-monitor-internal-mirror", root.mirrorActive ? "on" : "off"])
  }

  function applyBrightness(val) {
    var clamped = Math.max(0.01, Math.min(1, Number(val) || 0.01))
    root.brightnessLevel = clamped
    Util.execArgv(["brightnessctl", "set", Math.round(clamped * 100) + "%"])
  }

  function applyAudio(val) {
    var clamped = Math.max(0, Math.min(1, Number(val) || 0))
    root.audioFallbackLevel = clamped
    if (defaultSink && defaultSink.audio) {
      defaultSink.audio.volume = clamped
      if (clamped > 0 && defaultSink.audio.muted) defaultSink.audio.muted = false
    } else {
      if (clamped > 0 && root.audioFallbackMuted) root.audioFallbackMuted = false
      Util.execArgv(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(clamped * 100) + "%"])
    }
  }

  function toggleMute() {
    if (defaultSink && defaultSink.audio) {
      defaultSink.audio.muted = !defaultSink.audio.muted
    } else {
      root.audioFallbackMuted = !root.audioFallbackMuted
      Util.execArgv(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
    }
  }

  function selectOutputSink(node) {
    if (!node) return
    Pipewire.preferredDefaultAudioSink = node
    if (node.id !== undefined && node.name) {
      Util.execArgv(["omarchy-audio-output-set-default", String(node.id), String(node.name)])
    }
  }

  function setPowerProfile(profile) {
    var allowed = { "power-saver": true, "balanced": true, "performance": true }
    if (!allowed[profile]) return
    root.activePowerProfile = profile
    Util.execArgv(["omarchy-powerprofiles-set", profile])
  }

  function mediaPrevious() {
    var p = root.activePlayer
    if (p && p.canGoPrevious) p.previous()
  }

  function mediaPlayPause() {
    var p = root.activePlayer
    if (!p) return
    if (p.isPlaying && p.canPause) p.pause()
    else if (!p.isPlaying && p.canPlay) p.play()
    else if (p.canTogglePlaying) p.togglePlaying()
  }

  function mediaNext() {
    var p = root.activePlayer
    if (p && p.canGoNext) p.next()
  }

  function triggerCapture(fullscreen) {
    root.close()
    Util.execArgv([fullscreen ? "omarchy-capture-screenshot" : "omarchy-capture-region"])
  }

  function triggerScreenRecord() {
    root.close()
    Util.execArgv(["omarchy-capture-screenrecording"])
  }

  function triggerLockScreen() {
    root.close()
    Util.execArgv(["omarchy-system-lock"])
  }

  function triggerSettings() {
    root.close()
    Util.execArgv([
      "sh", "-c",
      'if command -v wacos-settings >/dev/null 2>&1; then exec wacos-settings; ' +
      'elif [ -x "$HOME/Projects/omarchy-shell/apps/settings/build/wacos-settings" ]; then exec "$HOME/Projects/omarchy-shell/apps/settings/build/wacos-settings"; ' +
      'else exec omarchy-shell omarchy.menu toggle; fi'
    ])
  }

  function openNetworkSettings() {
    root.close()
    Util.execArgv(["omarchy-shell", "omarchy.network", "toggle"])
  }

  function openBluetoothSettings() {
    root.close()
    Util.execArgv(["omarchy-shell", "omarchy.bluetooth", "toggle"])
  }

  function openDisplaySettings() {
    root.close()
    Util.execArgv(["omarchy-shell", "omarchy.monitor", "toggle"])
  }

  function openAudioSettings() {
    root.close()
    Util.execArgv(["omarchy-shell", "omarchy.audio", "toggle"])
  }

  function openLaunchpad() {
    root.close()
    Util.execArgv(["omarchy-shell", "macshell.wacos-launchpad", "toggle"])
  }

  function openSpotlight() {
    root.close()
    Util.execArgv(["omarchy-shell", "macshell.wacos-spotlight", "toggle"])
  }

  onPopupOpenChanged: {
    if (popupOpen) {
      if (!configLoaded) configFile.reload()
      refreshStatus()
      if (root.activeView === "wifi") refreshWifi()
      else if (root.activeView === "battery") refreshBattery()
    } else {
      root.activeView = "main"
      root.statusNotice = ""
    }
  }

  Component.onCompleted: {
    configFile.reload()
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Only bind PipeWire object tracking while popup is open (zero idle overhead)
  PwObjectTracker {
    objects: root.popupOpen ? root.outputSinks : []
  }

  FileView {
    id: configFile
    path: root.configPath
    printErrors: false
    preload: false
    onLoaded: {
      root.moduleConfig = Model.parseConfig(text())
      root.configLoaded = true
    }
    onLoadFailed: {
      root.configLoaded = true
    }
  }

  // One-shot focus expiry timer (ONLY runs when user selects "For 1 hour" or "Until evening")
  Timer {
    id: focusExpiryTimer
    repeat: false
    running: false
    onTriggered: root.setDndState(false, "off", 0)
  }

  // Short one-shot refresh timers after user actions (never idle loops)
  Timer {
    id: delayedStatusRefresh
    interval: 1200
    repeat: false
    running: false
    onTriggered: if (root.popupOpen) root.refreshStatus()
  }

  Timer {
    id: delayedWifiRefresh
    interval: 1800
    repeat: false
    running: false
    onTriggered: if (root.popupOpen && root.activeView === "wifi") root.refreshWifi()
  }

  Process {
    id: statusProbe
    command: [
      "sh", "-c",
      'wifi=$(nmcli -t -f WIFI g 2>/dev/null || echo unknown); ' +
      'bt=$(bluetoothctl show 2>/dev/null | awk \'/Powered:/{print $2; exit}\'); ' +
      'vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || echo ""); ' +
      'bri=$(brightnessctl -m 2>/dev/null | head -n1 | cut -d, -f4 | tr -d "%"); ' +
      'dnd=$(omarchy-shell notifications isDnd 2>/dev/null || echo off); ' +
      'anim_off=0; omarchy-hyprland-animations-off >/dev/null 2>&1 && anim_off=1; ' +
      'night=$(hyprctl hyprsunset temperature 2>/dev/null | awk \'{if ($1+0 > 0 && $1+0 < 6000) print "true"; else print "false"; exit}\'); ' +
      '[ -z "$night" ] && night=false; ' +
      'layout=$(omarchy-hyprland-workspace-layout-current 2>/dev/null || echo dwindle); ' +
      'mirror=0; [ -f "$HOME/.local/state/omarchy/toggles/hypr/internal-monitor-mirror.lua" ] && mirror=1; ' +
      'ext_mon=0; omarchy-hyprland-monitor-external-active >/dev/null 2>&1 && ext_mon=1; ' +
      'eth=0; nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -q "^ethernet:connected" && eth=1; ' +
      'rec=0; [ -n "$(omarchy-capture-screenrecording --status 2>/dev/null)" ] && rec=1; ' +
      'theme_mode=$(awk -F\'"\' \'/^mode[[:space:]]*=/{print $2; exit}\' "$HOME/.local/state/omarchy/current/theme/colors.toml" 2>/dev/null || echo dark); ' +
      'theme_name=$(omarchy-theme-current 2>/dev/null || echo ""); ' +
      'printf "wifi=%s\\nbt=%s\\nvol=%s\\nbri=%s\\ndnd=%s\\nanim_off=%s\\nnight=%s\\nlayout=%s\\nmirror=%s\\next_mon=%s\\neth=%s\\nrec=%s\\ntheme_mode=%s\\ntheme_name=%s\\n" ' +
      '"$wifi" "$bt" "$vol" "$bri" "$dnd" "$anim_off" "$night" "$layout" "$mirror" "$ext_mon" "$eth" "$rec" "$theme_mode" "$theme_name"'
    ]
    stdout: StdioCollector {
      onStreamFinished: root.applyStatusProbe(this.text)
    }
  }

  Process {
    id: wifiStatusProbe
    command: ["omarchy-network-wifi", "status", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parsed = Model.parseWifiStatusJson(this.text)
        if (!parsed) return
        root.wifiRadioOn = parsed.radioOn
        root.wifiConnected = parsed.connected
        root.wifiSsid = parsed.ssid
        root.wifiIp = parsed.ip
        root.wifiBand = parsed.band
        root.wifiSignal = parsed.signal
      }
    }
  }

  Process {
    id: wifiListProbe
    command: ["omarchy-network-wifi", "list", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.wifiScanning = false
        root.wifiNetworks = Model.parseWifiListJson(this.text)
      }
    }
    onRunningChanged: {
      if (!running && root.wifiScanning) root.wifiScanning = false
    }
  }

  Process {
    id: batteryProbe
    command: [
      "sh", "-c",
      'detail=$(omarchy-battery-status 2>/dev/null || echo ""); ' +
      'active=$(powerprofilesctl get 2>/dev/null || echo balanced); ' +
      'list=$(omarchy-powerprofiles-list 2>/dev/null || echo ""); ' +
      'printf "DETAIL=%s\\nACTIVE=%s\\n---PROFILES---\\n%s\\n" "$detail" "$active" "$list"'
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        var raw = String(this.text || "")
        var parts = raw.split("---PROFILES---")
        var head = Model.parseStatusProbe(parts[0] || "")
        if (head.DETAIL !== undefined) root.batteryDetailLine = Model.clampString(head.DETAIL, 120)
        if (head.ACTIVE !== undefined && head.ACTIVE !== "") root.activePowerProfile = head.ACTIVE
        root.powerProfiles = Model.parsePowerProfiles(parts[1] || "")
      }
    }
  }

  ShellIpc {
    target: "macshell.wacos-control-center"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function openView(viewName: string): void {
      root.activeView = Model.normalizeView(viewName)
      root.popupOpen = true
    }
    function toggleEdit(): void {
      if (!root.popupOpen) {
        root.activeView = "edit"
        root.popupOpen = true
      } else {
        root.activeView = (root.activeView === "edit") ? "main" : "edit"
      }
    }
  }

  // Reusable local components
  component PlainText: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: root.panelText
    elide: Text.ElideRight
  }

  component GlassCard: Rectangle {
    id: gcard
    radius: root.cardRadius
    color: root.bentoFill
    border.width: 1
    border.color: root.bentoBorder

    // Subtle Tahoe liquid-glass top specular highlight
    Rectangle {
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.topMargin: 1
      anchors.leftMargin: Math.max(Style.space(8), gcard.radius * 0.6)
      anchors.rightMargin: Math.max(Style.space(8), gcard.radius * 0.6)
      height: 1
      color: root.glassSheen
      opacity: 0.75
    }
  }

  component Medallion: Rectangle {
    id: med
    property string glyph: ""
    property bool activeOn: false
    property color activeColor: root.panelAccent
    property int size: Style.space(30)
    property int glyphSize: Style.font.subtitle

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    radius: height / 2
    color: activeOn ? activeColor : root.circleIdleFill

    Behavior on color {
      ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }

    PlainText {
      anchors.centerIn: parent
      text: med.glyph
      font.pixelSize: med.glyphSize
      color: med.activeOn
        ? (Util.luminance(med.activeColor) > 0.45 ? "#101318" : "#ffffff")
        : root.panelText
    }
  }

  component ConnectivityRow: Item {
    id: crow
    property string glyph: ""
    property string titleText: ""
    property string subText: ""
    property bool activeOn: false
    property color activeColor: root.panelAccent
    property bool expandable: true
    signal toggled()
    signal expanded()

    implicitHeight: Style.space(38)

    Rectangle {
      anchors.fill: parent
      anchors.margins: -Style.space(2)
      radius: root.chipRadius
      color: rowHover.containsMouse ? root.bentoHoverFill : "transparent"
      Behavior on color {
        ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
      }
    }

    RowLayout {
      anchors.fill: parent
      spacing: Style.space(8)

      Item {
        Layout.preferredWidth: Style.space(30)
        Layout.preferredHeight: Style.space(30)

        Medallion {
          anchors.centerIn: parent
          size: Style.space(30)
          glyphSize: Style.font.body
          glyph: crow.glyph
          activeOn: crow.activeOn
          activeColor: crow.activeColor
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: crow.toggled()
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(0)

        PlainText {
          Layout.fillWidth: true
          text: crow.titleText
          font.pixelSize: Style.font.body
          font.bold: true
        }

        PlainText {
          Layout.fillWidth: true
          text: crow.subText
          font.pixelSize: Style.font.caption
          color: root.subTextColor
        }
      }

      PlainText {
        visible: crow.expandable
        text: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
        font.pixelSize: Style.font.body
        color: root.subTextColor
      }
    }

    MouseArea {
      id: rowHover
      anchors.fill: parent
      anchors.leftMargin: Style.space(34)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        if (crow.expandable) crow.expanded()
        else crow.toggled()
      }
    }
  }

  component MiniToggleTile: Rectangle {
    id: mtile
    property string glyph: ""
    property string labelText: ""
    property bool activeOn: false
    property color activeColor: root.panelAccent
    signal clicked()
    signal rightClicked()

    Layout.fillWidth: true
    implicitHeight: Style.space(62)
    radius: root.cardRadius
    color: activeOn
      ? Util.alpha(activeColor, root.isLightSurface ? 0.18 : 0.28)
      : (mtMouse.containsMouse ? root.bentoHoverFill : root.bentoFill)
    border.width: 1
    border.color: activeOn ? Util.alpha(activeColor, 0.55) : root.bentoBorder

    Behavior on color {
      ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }

    ColumnLayout {
      anchors.centerIn: parent
      spacing: Style.space(4)

      Medallion {
        Layout.alignment: Qt.AlignHCenter
        size: Style.space(28)
        glyphSize: Style.font.body
        glyph: mtile.glyph
        activeOn: mtile.activeOn
        activeColor: mtile.activeColor
      }

      PlainText {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: mtile.width - Style.space(6)
        text: mtile.labelText
        font.pixelSize: Style.font.caption
        font.bold: mtile.activeOn
        horizontalAlignment: Text.AlignHCenter
      }
    }

    MouseArea {
      id: mtMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) mtile.rightClicked()
        else mtile.clicked()
      }
    }
  }

  component UtilityPill: Rectangle {
    id: upill
    property string glyph: ""
    property string labelText: ""
    property bool activeOn: false
    property color activeColor: root.panelAccent
    signal clicked()
    signal rightClicked()

    Layout.fillWidth: true
    implicitHeight: Style.space(46)
    radius: root.chipRadius
    color: activeOn
      ? Util.alpha(activeColor, root.isLightSurface ? 0.20 : 0.30)
      : (upMouse.containsMouse ? root.bentoHoverFill : root.bentoFill)
    border.width: 1
    border.color: activeOn ? Util.alpha(activeColor, 0.55) : root.bentoBorder

    Behavior on color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }

    ColumnLayout {
      anchors.centerIn: parent
      spacing: Style.space(2)

      PlainText {
        Layout.alignment: Qt.AlignHCenter
        text: upill.glyph
        font.pixelSize: Style.font.subtitle
        color: upill.activeOn ? upill.activeColor : root.panelText
      }

      PlainText {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: upill.width - Style.space(4)
        text: upill.labelText
        font.pixelSize: Math.max(9, Style.font.caption - 1)
        color: upill.activeOn ? root.panelText : root.subTextColor
        horizontalAlignment: Text.AlignHCenter
      }
    }

    MouseArea {
      id: upMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) upill.rightClicked()
        else upill.clicked()
      }
    }
  }

  component MediaButton: Rectangle {
    id: mbtn
    property string glyph: ""
    property bool controlEnabled: true
    signal clicked()

    implicitWidth: Style.space(28)
    implicitHeight: Style.space(28)
    radius: height / 2
    opacity: controlEnabled ? 1.0 : 0.32
    color: (controlEnabled && mbtnMouse.containsMouse) ? root.bentoHoverFill : "transparent"

    Behavior on color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }

    PlainText {
      anchors.centerIn: parent
      text: mbtn.glyph
      font.pixelSize: Style.font.subtitle
      color: (mbtn.controlEnabled && mbtnMouse.containsMouse) ? root.panelAccent : root.panelText
    }

    MouseArea {
      id: mbtnMouse
      anchors.fill: parent
      enabled: mbtn.controlEnabled
      hoverEnabled: true
      cursorShape: mbtn.controlEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: mbtn.clicked()
    }
  }

  component SwitchPill: Rectangle {
    id: sw
    property bool activeOn: false
    property color activeColor: root.panelAccent
    signal toggled()

    implicitWidth: Style.space(38)
    implicitHeight: Style.space(22)
    radius: height / 2
    color: activeOn ? activeColor : root.circleIdleFill

    Behavior on color {
      ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }

    Rectangle {
      width: Style.space(18)
      height: Style.space(18)
      radius: height / 2
      y: (parent.height - height) / 2
      x: sw.activeOn ? (parent.width - width - 2) : 2
      color: "#ffffff"

      Behavior on x {
        NumberAnimation {
          duration: Style.duration(140)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
    }
  }

  component SubpageHeader: RowLayout {
    id: sph
    property string titleText: ""
    property string trailingGlyph: ""
    property bool hasTrailing: false
    property bool showSwitch: false
    property bool switchOn: false
    property color switchColor: root.panelAccent
    signal trailingClicked()
    signal switchToggled()

    Layout.fillWidth: true
    spacing: Style.space(8)

    Rectangle {
      Layout.preferredWidth: Style.space(28)
      Layout.preferredHeight: Style.space(28)
      radius: height / 2
      color: backMouse.containsMouse ? root.bentoHoverFill : root.bentoFill
      border.width: 1
      border.color: root.bentoBorder

      PlainText {
        anchors.centerIn: parent
        text: Commons.I18n.rightToLeft ? "\u{F0142}" : "\u{F0141}"
        font.pixelSize: Style.font.subtitle
      }

      MouseArea {
        id: backMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.goBack()
      }
    }

    PlainText {
      Layout.fillWidth: true
      text: sph.titleText
      font.pixelSize: Style.font.subtitle
      font.bold: true
    }

    Rectangle {
      visible: sph.hasTrailing
      Layout.preferredWidth: Style.space(26)
      Layout.preferredHeight: Style.space(26)
      radius: height / 2
      color: trMouse.containsMouse ? root.bentoHoverFill : "transparent"

      PlainText {
        anchors.centerIn: parent
        text: sph.trailingGlyph
        font.pixelSize: Style.font.body
        color: root.subTextColor
      }

      MouseArea {
        id: trMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sph.trailingClicked()
      }
    }

    SwitchPill {
      visible: sph.showSwitch
      activeOn: sph.switchOn
      activeColor: sph.switchColor
      onToggled: sph.switchToggled()
    }
  }

  component SubpageRow: Rectangle {
    id: sprow
    property string glyph: ""
    property string titleText: ""
    property string subText: ""
    property bool activeOn: false
    property bool showCheck: false
    property color activeColor: root.panelAccent
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: Style.space(42)
    radius: root.chipRadius
    color: activeOn
      ? Util.alpha(activeColor, root.isLightSurface ? 0.14 : 0.22)
      : (spMouse.containsMouse ? root.bentoHoverFill : "transparent")
    border.width: activeOn ? 1 : 0
    border.color: Util.alpha(activeColor, 0.45)

    Behavior on color {
      ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(8)

      Medallion {
        size: Style.space(26)
        glyphSize: Style.font.body
        glyph: sprow.glyph
        activeOn: sprow.activeOn
        activeColor: sprow.activeColor
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        PlainText {
          Layout.fillWidth: true
          text: sprow.titleText
          font.pixelSize: Style.font.body
          font.bold: sprow.activeOn
        }

        PlainText {
          Layout.fillWidth: true
          visible: sprow.subText !== ""
          text: sprow.subText
          font.pixelSize: Style.font.caption
          color: root.subTextColor
        }
      }

      PlainText {
        visible: sprow.showCheck
        text: "\u{F012C}"
        font.pixelSize: Style.font.body
        color: sprow.activeColor
      }
    }

    MouseArea {
      id: spMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: sprow.clicked()
    }
  }

  component FooterLinkButton: Rectangle {
    id: flb
    property string labelText: ""
    property string glyph: "\u{F0493}"
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: Style.space(32)
    radius: root.chipRadius
    color: flMouse.containsMouse ? root.bentoHoverFill : root.bentoFill
    border.width: 1
    border.color: root.bentoBorder

    RowLayout {
      anchors.centerIn: parent
      spacing: Style.space(6)

      PlainText {
        text: flb.glyph
        font.pixelSize: Style.font.body
        color: root.subTextColor
      }

      PlainText {
        text: flb.labelText
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }

    MouseArea {
      id: flMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: flb.clicked()
    }
  }

  // Bar trigger icon (Control Center sliders glyph)
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F1542}"
    active: root.popupOpen || root.screenRecording
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.toggle()
      } else if (mouseButton === Qt.RightButton) {
        root.activeView = "edit"
        root.popupOpen = true
      }
    }
  }

  // Tahoe / Sequoia Bento Liquid Glass PopupCard
  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    padding: Style.space(12)
    contentWidth: popup.fittedContentWidth(Style.space(368))
    contentHeight: popup.fittedContentHeight(viewStack.implicitHeight, Style.space(620))

    Item {
      id: viewStack
      width: parent.width
      implicitHeight: activeContainerHeight
      focus: root.popupOpen

      readonly property real activeContainerHeight: {
        if (root.activeView === "wifi") return wifiView.implicitHeight
        if (root.activeView === "bluetooth") return btView.implicitHeight
        if (root.activeView === "focus") return focusView.implicitHeight
        if (root.activeView === "display") return displayView.implicitHeight
        if (root.activeView === "sound") return soundView.implicitHeight
        if (root.activeView === "battery") return batteryView.implicitHeight
        if (root.activeView === "edit") return editView.implicitHeight
        return mainView.implicitHeight
      }

      Keys.onEscapePressed: {
        if (root.activeView !== "main") root.goBack()
        else root.close()
      }

      // Main Bento Grid View
      ColumnLayout {
        id: mainView
        width: parent.width
        visible: root.activeView === "main"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        // Compact header bar
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)

          PlainText {
            Layout.fillWidth: true
            text: strings.t("title")
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Rectangle {
            visible: root.screenRecording
            height: Style.space(22)
            width: recRow.implicitWidth + Style.space(12)
            radius: height / 2
            color: Util.alpha(root.recordRed, 0.22)
            border.width: 1
            border.color: Util.alpha(root.recordRed, 0.65)

            RowLayout {
              id: recRow
              anchors.centerIn: parent
              spacing: Style.space(4)

              Rectangle {
                width: Style.space(6)
                height: Style.space(6)
                radius: height / 2
                color: root.recordRed
              }

              PlainText {
                text: strings.t("quick.recording")
                font.pixelSize: Style.font.caption
                font.bold: true
                color: root.recordRed
              }
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.triggerScreenRecord()
            }
          }

          Rectangle {
            height: Style.space(24)
            width: editBtnRow.implicitWidth + Style.space(14)
            radius: height / 2
            color: editBtnMouse.containsMouse ? root.bentoHoverFill : root.bentoFill
            border.width: 1
            border.color: root.bentoBorder

            RowLayout {
              id: editBtnRow
              anchors.centerIn: parent
              spacing: Style.space(4)

              PlainText {
                text: "\u{F0CB6}"
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }

              PlainText {
                text: strings.t("edit")
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            MouseArea {
              id: editBtnMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.navigateTo("edit")
            }
          }
        }

        // Row 1: Connectivity card (left) + Focus & 3 Quick Toggles (right)
        RowLayout {
          Layout.fillWidth: true
          visible: root.moduleShown("connectivity") || root.moduleShown("focus")
          spacing: Style.space(9)

          GlassCard {
            Layout.fillWidth: true
            Layout.preferredWidth: root.moduleShown("focus") ? Style.space(162) : mainView.width
            Layout.fillHeight: true
            visible: root.moduleShown("connectivity")
            implicitHeight: connCol.implicitHeight + Style.space(16)

            ColumnLayout {
              id: connCol
              anchors.fill: parent
              anchors.margins: Style.space(9)
              spacing: Style.space(6)

              ConnectivityRow {
                Layout.fillWidth: true
                glyph: root.effectiveWifiOn ? "\u{F05A9}" : "\u{F05AA}"
                titleText: strings.t("wifi.title")
                subText: root.wifiSubtitle
                activeOn: root.effectiveWifiOn
                activeColor: root.panelAccent
                onToggled: root.toggleWifi()
                onExpanded: root.navigateTo("wifi")
              }

              ConnectivityRow {
                Layout.fillWidth: true
                glyph: root.btActive ? (root.btConnectedCount > 0 ? "\u{F00B1}" : "\u{F00AF}") : "\u{F00B2}"
                titleText: strings.t("bluetooth.title")
                subText: root.btSubtitle
                activeOn: root.btActive
                activeColor: root.panelAccent
                onToggled: root.toggleBluetooth()
                onExpanded: root.navigateTo("bluetooth")
              }

              ConnectivityRow {
                Layout.fillWidth: true
                glyph: root.ethernetConnected ? "\u{F0200}" : "\u{F001D}"
                titleText: root.ethernetConnected ? strings.t("airplane.ethernet") : strings.t("airplane.title")
                subText: root.ethernetConnected ? strings.t("connected") : (root.airplaneActive ? strings.t("airplane.active") : strings.t("airplane.ready"))
                activeOn: root.ethernetConnected || root.airplaneActive
                activeColor: root.airplaneActive ? root.amberAccent : root.panelAccent
                expandable: false
                onToggled: root.toggleAirplane()
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: root.moduleShown("connectivity") ? Style.space(173) : mainView.width
            visible: root.moduleShown("focus")
            spacing: Style.space(9)

            // Focus / Do Not Disturb card
            GlassCard {
              Layout.fillWidth: true
              implicitHeight: Style.space(62)
              color: root.dndActive
                ? Util.alpha(root.indigoAccent, root.isLightSurface ? 0.18 : 0.28)
                : (focusCardMouse.containsMouse ? root.bentoHoverFill : root.bentoFill)
              border.color: root.dndActive ? Util.alpha(root.indigoAccent, 0.55) : root.bentoBorder

              RowLayout {
                anchors.fill: parent
                anchors.margins: Style.space(9)
                spacing: Style.space(8)

                Item {
                  Layout.preferredWidth: Style.space(32)
                  Layout.preferredHeight: Style.space(32)

                  Medallion {
                    anchors.centerIn: parent
                    size: Style.space(32)
                    glyphSize: Style.font.subtitle
                    glyph: "\u{F0F65}"
                    activeOn: root.dndActive
                    activeColor: root.indigoAccent
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleDnd()
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 0

                  PlainText {
                    Layout.fillWidth: true
                    text: strings.t("focus.title")
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  PlainText {
                    Layout.fillWidth: true
                    text: root.focusStatusLabel
                    font.pixelSize: Style.font.caption
                    color: root.subTextColor
                  }
                }

                PlainText {
                  text: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
                  font.pixelSize: Style.font.body
                  color: root.subTextColor
                }
              }

              MouseArea {
                id: focusCardMouse
                anchors.fill: parent
                anchors.leftMargin: Style.space(38)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.navigateTo("focus")
              }
            }

            // Tahoe Quick Toggles Trio (Appearance, Stage/Layout, Night Shift)
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)

              MiniToggleTile {
                glyph: root.themeMode === "light" ? "\u{F05A8}" : "\u{F050E}"
                labelText: root.themeMode === "light" ? strings.t("appearance.light") : strings.t("appearance.dark")
                activeOn: root.themeMode === "dark"
                activeColor: root.panelAccent
                onClicked: root.toggleAppearance()
              }

              MiniToggleTile {
                glyph: root.layoutMode === "floating" ? "\u{F003D}" : "\u{F11D9}"
                labelText: root.layoutLabel
                activeOn: root.layoutMode === "floating"
                activeColor: root.panelAccent
                onClicked: root.cycleLayoutMode()
                onRightClicked: root.toggleAnimations()
              }

              MiniToggleTile {
                glyph: "\u{F059A}"
                labelText: strings.t("nightshift.short")
                activeOn: root.nightShiftActive
                activeColor: root.amberAccent
                onClicked: root.toggleNightShift()
              }
            }
          }
        }

        // Display Module
        GlassCard {
          Layout.fillWidth: true
          visible: root.moduleShown("display")
          implicitHeight: dispCol.implicitHeight + Style.space(18)

          ColumnLayout {
            id: dispCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(5)

            Item {
              Layout.fillWidth: true
              implicitHeight: dispHeaderRow.implicitHeight

              RowLayout {
                id: dispHeaderRow
                anchors.fill: parent
                spacing: Style.space(8)

                PlainText {
                  text: "\u{F00E0}"
                  font.pixelSize: Style.font.body
                  color: root.nightShiftActive ? root.amberAccent : root.panelText
                }

                PlainText {
                  Layout.fillWidth: true
                  text: strings.t("display.title")
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                PlainText {
                  visible: root.brightnessSupported
                  text: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(root.brightnessLevel * 100)))
                  font.pixelSize: Style.font.caption
                  color: root.subTextColor
                }

                PlainText {
                  text: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
                  font.pixelSize: Style.font.body
                  color: root.subTextColor
                }
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.navigateTo("display")
              }
            }

            PanelSlider {
              Layout.fillWidth: true
              bar: root.bar
              minimum: 0.01
              maximum: 1.0
              step: 0.02
              value: root.brightnessLevel
              trackColor: root.circleIdleFill
              fillColor: root.nightShiftActive ? root.amberAccent : root.panelAccent
              knobColor: "#ffffff"
              onMoved: function(v) { root.applyBrightness(v) }
              onReleased: function(v) { root.applyBrightness(v) }
            }
          }
        }

        // Sound Module
        GlassCard {
          Layout.fillWidth: true
          visible: root.moduleShown("sound")
          implicitHeight: sndCol.implicitHeight + Style.space(18)

          ColumnLayout {
            id: sndCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(5)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              Item {
                Layout.preferredWidth: Style.space(20)
                Layout.preferredHeight: Style.space(20)

                PlainText {
                  anchors.centerIn: parent
                  text: Model.volumeGlyph(root.audioMuted, root.audioLevel)
                  font.pixelSize: Style.font.body
                  color: root.audioMuted ? Commons.Color.muted : root.panelText
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.toggleMute()
                }
              }

              Item {
                Layout.fillWidth: true
                implicitHeight: sndHeaderRow.implicitHeight

                RowLayout {
                  id: sndHeaderRow
                  anchors.fill: parent
                  spacing: Style.space(6)

                  PlainText {
                    Layout.fillWidth: true
                    text: strings.t("sound.title")
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  PlainText {
                    text: root.audioMuted
                      ? strings.t("sound.muted")
                      : strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(root.audioLevel * 100)))
                    font.pixelSize: Style.font.caption
                    color: root.subTextColor
                  }

                  PlainText {
                    text: Commons.I18n.rightToLeft ? "\u{F0141}" : "\u{F0142}"
                    font.pixelSize: Style.font.body
                    color: root.subTextColor
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.navigateTo("sound")
                }
              }
            }

            PanelSlider {
              Layout.fillWidth: true
              bar: root.bar
              minimum: 0.0
              maximum: 1.0
              step: 0.02
              value: root.audioMuted ? 0 : root.audioLevel
              trackColor: root.circleIdleFill
              fillColor: root.audioMuted ? Commons.Color.muted : root.panelAccent
              knobColor: "#ffffff"
              onMoved: function(v) { root.applyAudio(v) }
              onReleased: function(v) { root.applyAudio(v) }
              onRightClicked: root.toggleMute()
            }
          }
        }

        // Now Playing Media Module
        GlassCard {
          Layout.fillWidth: true
          visible: root.moduleShown("media")
          implicitHeight: mediaRow.implicitHeight + Style.space(18)

          RowLayout {
            id: mediaRow
            anchors.fill: parent
            anchors.margins: Style.space(9)
            spacing: Style.space(10)

            Rectangle {
              Layout.preferredWidth: Style.space(42)
              Layout.preferredHeight: Style.space(42)
              radius: root.chipRadius
              color: root.mediaPlaying ? Util.alpha(root.panelAccent, 0.22) : root.circleIdleFill
              clip: true

              SizedImage {
                id: artImage
                anchors.fill: parent
                crop: true
                cache: false
                url: root.mediaArtUrl
                visible: root.mediaArtUrl !== ""
              }

              PlainText {
                anchors.centerIn: parent
                visible: root.mediaArtUrl === ""
                text: "\u{F0387}"
                font.pixelSize: Style.font.iconLarge
                color: root.mediaPlaying ? root.panelAccent : root.subTextColor
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.space(1)

              PlainText {
                Layout.fillWidth: true
                text: root.hasMedia ? (root.mediaTitle || strings.t("media.title")) : strings.t("media.idle")
                font.pixelSize: Style.font.body
                font.bold: true
                color: root.hasMedia ? root.panelText : root.subTextColor
              }

              PlainText {
                Layout.fillWidth: true
                text: root.hasMedia ? (root.mediaArtist || root.mediaAlbum) : strings.t("media.idleHint")
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }
            }

            RowLayout {
              spacing: Style.space(2)
              LayoutMirroring.enabled: false
              LayoutMirroring.childrenInherit: true

              MediaButton {
                glyph: "\u{F04AE}"
                controlEnabled: root.mediaCanPrev
                onClicked: root.mediaPrevious()
              }

              MediaButton {
                glyph: root.mediaPlaying ? "\u{F03E4}" : "\u{F040A}"
                controlEnabled: root.mediaCanToggle
                onClicked: root.mediaPlayPause()
              }

              MediaButton {
                glyph: "\u{F04AD}"
                controlEnabled: root.mediaCanNext
                onClicked: root.mediaNext()
              }
            }
          }
        }

        // Quick Utilities Row
        RowLayout {
          Layout.fillWidth: true
          visible: root.moduleShown("utilities")
          spacing: Style.space(7)

          UtilityPill {
            glyph: "\u{F019F}"
            labelText: strings.t("quick.capture")
            onClicked: root.triggerCapture(false)
            onRightClicked: root.triggerCapture(true)
          }

          UtilityPill {
            glyph: root.screenRecording ? "\u{F043E}" : "\u{F044B}"
            labelText: root.screenRecording ? strings.t("quick.recording") : strings.t("quick.record")
            activeOn: root.screenRecording
            activeColor: root.recordRed
            onClicked: root.triggerScreenRecord()
          }

          UtilityPill {
            glyph: Model.batteryGlyph(root.batteryPercent, root.batteryCharging)
            labelText: root.batteryPresent
              ? strings.t("percent").arg(Commons.I18n.formatNumber(root.batteryPercent))
              : strings.t("battery.desktop")
            activeOn: root.batteryCharging
            activeColor: "#30d158"
            onClicked: root.navigateTo("battery")
          }

          UtilityPill {
            glyph: "\u{F033E}"
            labelText: strings.t("quick.lock")
            onClicked: root.triggerLockScreen()
          }

          UtilityPill {
            glyph: "\u{F0493}"
            labelText: strings.t("quick.settings")
            onClicked: root.triggerSettings()
          }
        }
      }

      // Sub-view: Wi-Fi Networks
      ColumnLayout {
        id: wifiView
        width: parent.width
        visible: root.activeView === "wifi"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("wifi.title")
          hasTrailing: true
          trailingGlyph: "\u{F0450}"
          showSwitch: true
          switchOn: root.effectiveWifiOn
          onTrailingClicked: root.refreshWifi()
          onSwitchToggled: root.toggleWifi()
        }

        GlassCard {
          Layout.fillWidth: true
          visible: root.effectiveWifiOn && root.wifiConnected && root.wifiSsid !== ""
          implicitHeight: activeNetCol.implicitHeight + Style.space(16)

          RowLayout {
            id: activeNetCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(9)

            Medallion {
              size: Style.space(30)
              glyphSize: Style.font.body
              glyph: "\u{F05A9}"
              activeOn: true
              activeColor: root.panelAccent
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 1

              PlainText {
                Layout.fillWidth: true
                text: root.wifiSsid
                font.pixelSize: Style.font.body
                font.bold: true
              }

              PlainText {
                Layout.fillWidth: true
                text: {
                  var bits = []
                  if (root.wifiIp) bits.push(strings.t("wifi.ipLabel").arg(root.wifiIp))
                  if (root.wifiBand) bits.push(strings.t("wifi.bandLabel").arg(root.wifiBand))
                  if (root.wifiSignal > 0) bits.push(strings.t("percent").arg(Commons.I18n.formatNumber(root.wifiSignal)))
                  return bits.length > 0 ? bits.join(" · ") : strings.t("connected")
                }
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }
            }

            Rectangle {
              height: Style.space(24)
              width: discLabel.implicitWidth + Style.space(14)
              radius: height / 2
              color: root.circleIdleFill

              PlainText {
                id: discLabel
                anchors.centerIn: parent
                text: strings.t("wifi.disconnect")
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.disconnectWifi()
              }
            }
          }
        }

        PlainText {
          visible: root.statusNotice !== ""
          Layout.fillWidth: true
          text: root.statusNotice
          font.pixelSize: Style.font.caption
          color: root.panelAccent
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: wifiListBox.implicitHeight + Style.space(14)

          ColumnLayout {
            id: wifiListBox
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            RowLayout {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              Layout.rightMargin: Style.space(4)

              PlainText {
                Layout.fillWidth: true
                text: strings.t("wifi.networks")
                font.pixelSize: Style.font.caption
                font.bold: true
                color: root.subTextColor
              }

              PlainText {
                visible: root.wifiNetworks.length > 0
                text: strings.tn("wifi.count", root.wifiNetworks.length).arg(Commons.I18n.formatNumber(root.wifiNetworks.length))
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }
            }

            PlainText {
              visible: !root.effectiveWifiOn
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("wifi.disabledHint")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            PlainText {
              visible: root.effectiveWifiOn && root.wifiScanning && root.wifiNetworks.length === 0
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("loading")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            PlainText {
              visible: root.effectiveWifiOn && !root.wifiScanning && root.wifiNetworks.length === 0
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("wifi.empty")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            Repeater {
              model: root.effectiveWifiOn ? root.wifiNetworks.slice(0, 7) : []

              SubpageRow {
                required property var modelData
                glyph: "\u{F05A9}"
                titleText: modelData.ssid
                subText: {
                  var parts = [strings.t("percent").arg(Commons.I18n.formatNumber(modelData.signal))]
                  if (modelData.connected) parts.push(strings.t("connected"))
                  else if (modelData.known) parts.push(strings.t("wifi.known"))
                  else if (modelData.isOpen) parts.push(strings.t("wifi.open"))
                  else parts.push(strings.t("wifi.secured"))
                  return parts.join(" · ")
                }
                activeOn: !!modelData.connected
                showCheck: !!modelData.connected
                onClicked: {
                  if (modelData.connected) return
                  if (modelData.known || modelData.isOpen) root.connectWifi(modelData.ssid)
                  else root.openNetworkSettings()
                }
              }
            }
          }
        }

        FooterLinkButton {
          labelText: strings.t("wifi.moreSettings")
          onClicked: root.openNetworkSettings()
        }
      }

      // Sub-view: Bluetooth Paired Devices
      ColumnLayout {
        id: btView
        width: parent.width
        visible: root.activeView === "bluetooth"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("bluetooth.title")
          showSwitch: true
          switchOn: root.btActive
          onSwitchToggled: root.toggleBluetooth()
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: btListCol.implicitHeight + Style.space(14)

          ColumnLayout {
            id: btListCol
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            PlainText {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              text: strings.t("bluetooth.devices")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: root.subTextColor
            }

            PlainText {
              visible: !root.btActive
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("bluetooth.disabledHint")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            PlainText {
              visible: root.btActive && root.btPairedDevices.length === 0
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("bluetooth.empty")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            Repeater {
              model: root.btActive ? root.btPairedDevices.slice(0, 8) : []

              SubpageRow {
                required property var modelData
                glyph: Model.btDeviceGlyph(modelData)
                titleText: Model.btDeviceLabel(modelData, strings.t("unknown"))
                subText: modelData.connected ? strings.t("connected") : strings.t("bluetooth.paired")
                activeOn: !!modelData.connected
                showCheck: !!modelData.connected
                onClicked: root.toggleBluetoothDevice(modelData)
              }
            }
          }
        }

        FooterLinkButton {
          labelText: strings.t("bluetooth.moreSettings")
          onClicked: root.openBluetoothSettings()
        }
      }

      // Sub-view: Focus / Do Not Disturb
      ColumnLayout {
        id: focusView
        width: parent.width
        visible: root.activeView === "focus"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("focus.title")
          showSwitch: true
          switchOn: root.dndActive
          switchColor: root.indigoAccent
          onSwitchToggled: root.toggleDnd()
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: focusListCol.implicitHeight + Style.space(14)

          ColumnLayout {
            id: focusListCol
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            PlainText {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              text: strings.t("focus.options")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: root.subTextColor
            }

            SubpageRow {
              glyph: "\u{F0F65}"
              titleText: strings.t("focus.dnd")
              subText: strings.t("focus.alwaysOn")
              activeOn: root.dndActive && root.focusMode === "dnd"
              showCheck: root.dndActive && root.focusMode === "dnd"
              activeColor: root.indigoAccent
              onClicked: root.setDndState(!(root.dndActive && root.focusMode === "dnd"), "dnd", 0)
            }

            SubpageRow {
              glyph: "\u{F0150}"
              titleText: strings.t("focus.forOneHour")
              subText: (root.dndActive && root.focusMode === "hour" && root.focusUntilLabel)
                ? strings.t("focus.untilTime").arg(root.focusUntilLabel) : ""
              activeOn: root.dndActive && root.focusMode === "hour"
              showCheck: root.dndActive && root.focusMode === "hour"
              activeColor: root.indigoAccent
              onClicked: root.activateFocusForHour()
            }

            SubpageRow {
              glyph: "\u{F0594}"
              titleText: strings.t("focus.untilEvening")
              subText: (root.dndActive && root.focusMode === "evening" && root.focusUntilLabel)
                ? strings.t("focus.untilTime").arg(root.focusUntilLabel) : ""
              activeOn: root.dndActive && root.focusMode === "evening"
              showCheck: root.dndActive && root.focusMode === "evening"
              activeColor: root.indigoAccent
              onClicked: root.activateFocusUntilEvening()
            }
          }
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: fxRow.implicitHeight + Style.space(14)

          ColumnLayout {
            id: fxRow
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            PlainText {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              text: strings.t("focus.motion")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: root.subTextColor
            }

            SubpageRow {
              glyph: "\u{F05D8}"
              titleText: strings.t("animations.title")
              subText: root.animationsActive ? strings.t("animations.on") : strings.t("animations.off")
              activeOn: root.animationsActive
              showCheck: root.animationsActive
              onClicked: root.toggleAnimations()
            }
          }
        }
      }

      // Sub-view: Display
      ColumnLayout {
        id: displayView
        width: parent.width
        visible: root.activeView === "display"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("display.title")
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: dispSubCol.implicitHeight + Style.space(18)

          ColumnLayout {
            id: dispSubCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(6)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              PlainText {
                text: "\u{F00E0}"
                font.pixelSize: Style.font.body
              }

              PlainText {
                Layout.fillWidth: true
                text: strings.t("display.brightness")
                font.pixelSize: Style.font.body
                font.bold: true
              }

              PlainText {
                text: strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(root.brightnessLevel * 100)))
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }
            }

            PanelSlider {
              Layout.fillWidth: true
              bar: root.bar
              minimum: 0.01
              maximum: 1.0
              step: 0.02
              value: root.brightnessLevel
              trackColor: root.circleIdleFill
              fillColor: root.nightShiftActive ? root.amberAccent : root.panelAccent
              knobColor: "#ffffff"
              onMoved: function(v) { root.applyBrightness(v) }
              onReleased: function(v) { root.applyBrightness(v) }
            }
          }
        }

        PlainText {
          visible: root.statusNotice !== ""
          Layout.fillWidth: true
          text: root.statusNotice
          font.pixelSize: Style.font.caption
          color: root.amberAccent
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: dispOpts.implicitHeight + Style.space(14)

          ColumnLayout {
            id: dispOpts
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            SubpageRow {
              glyph: "\u{F059A}"
              titleText: strings.t("nightshift.title")
              subText: root.nightShiftActive ? strings.t("nightshift.on") : strings.t("nightshift.off")
              activeOn: root.nightShiftActive
              showCheck: root.nightShiftActive
              activeColor: root.amberAccent
              onClicked: root.toggleNightShift()
            }

            SubpageRow {
              glyph: "\u{F037A}"
              titleText: strings.t("display.mirror")
              subText: root.mirrorActive
                ? strings.t("display.mirrorOn")
                : (root.hasExternalMonitor ? strings.t("display.mirrorOff") : strings.t("display.mirrorNoExt"))
              activeOn: root.mirrorActive
              showCheck: root.mirrorActive
              onClicked: root.toggleMirror()
            }

            SubpageRow {
              glyph: root.themeMode === "light" ? "\u{F05A8}" : "\u{F050E}"
              titleText: strings.t("appearance.title")
              subText: root.themeMode === "light" ? strings.t("appearance.light") : strings.t("appearance.dark")
              activeOn: root.themeMode === "dark"
              showCheck: false
              onClicked: root.toggleAppearance()
            }
          }
        }

        FooterLinkButton {
          labelText: strings.t("display.moreSettings")
          onClicked: root.openDisplaySettings()
        }
      }

      // Sub-view: Sound & Output Sink Selector
      ColumnLayout {
        id: soundView
        width: parent.width
        visible: root.activeView === "sound"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("sound.title")
          showSwitch: true
          switchOn: !root.audioMuted
          onSwitchToggled: root.toggleMute()
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: sndSubCol.implicitHeight + Style.space(18)

          ColumnLayout {
            id: sndSubCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(6)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              PlainText {
                text: Model.volumeGlyph(root.audioMuted, root.audioLevel)
                font.pixelSize: Style.font.body
              }

              PlainText {
                Layout.fillWidth: true
                text: root.activeSinkName
                font.pixelSize: Style.font.body
                font.bold: true
              }

              PlainText {
                text: root.audioMuted
                  ? strings.t("sound.muted")
                  : strings.t("percent").arg(Commons.I18n.formatNumber(Math.round(root.audioLevel * 100)))
                font.pixelSize: Style.font.caption
                color: root.subTextColor
              }
            }

            PanelSlider {
              Layout.fillWidth: true
              bar: root.bar
              minimum: 0.0
              maximum: 1.0
              step: 0.02
              value: root.audioMuted ? 0 : root.audioLevel
              trackColor: root.circleIdleFill
              fillColor: root.audioMuted ? Commons.Color.muted : root.panelAccent
              knobColor: "#ffffff"
              onMoved: function(v) { root.applyAudio(v) }
              onReleased: function(v) { root.applyAudio(v) }
              onRightClicked: root.toggleMute()
            }
          }
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: sinkListCol.implicitHeight + Style.space(14)

          ColumnLayout {
            id: sinkListCol
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            PlainText {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              text: strings.t("sound.output")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: root.subTextColor
            }

            PlainText {
              visible: root.outputSinks.length === 0
              Layout.fillWidth: true
              Layout.margins: Style.space(8)
              text: strings.t("sound.noDevices")
              font.pixelSize: Style.font.caption
              color: root.subTextColor
            }

            Repeater {
              model: root.outputSinks.slice(0, 8)

              SubpageRow {
                required property var modelData
                readonly property bool isCurrent: !!root.defaultSink && modelData.id === root.defaultSink.id
                glyph: Model.sinkGlyph(modelData)
                titleText: Model.sinkLabel(modelData, strings.t("sound.output"))
                activeOn: isCurrent
                showCheck: isCurrent
                onClicked: root.selectOutputSink(modelData)
              }
            }
          }
        }

        FooterLinkButton {
          labelText: strings.t("sound.moreSettings")
          onClicked: root.openAudioSettings()
        }
      }

      // Sub-view: Battery & Power Modes
      ColumnLayout {
        id: batteryView
        width: parent.width
        visible: root.activeView === "battery"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("battery.title")
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: batCardCol.implicitHeight + Style.space(18)

          ColumnLayout {
            id: batCardCol
            anchors.fill: parent
            anchors.margins: Style.space(10)
            spacing: Style.space(6)

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(10)

              Medallion {
                size: Style.space(36)
                glyphSize: Style.font.iconLarge
                glyph: Model.batteryGlyph(root.batteryPercent, root.batteryCharging)
                activeOn: root.batteryCharging
                activeColor: "#30d158"
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                PlainText {
                  Layout.fillWidth: true
                  text: root.batteryPresent
                    ? strings.t("percent").arg(Commons.I18n.formatNumber(root.batteryPercent))
                    : strings.t("battery.noBattery")
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }

                PlainText {
                  Layout.fillWidth: true
                  text: root.batteryDetailLine !== "" ? root.batteryDetailLine : root.batteryStatusLabel
                  font.pixelSize: Style.font.caption
                  color: root.subTextColor
                }
              }
            }
          }
        }

        GlassCard {
          Layout.fillWidth: true
          visible: root.powerProfiles.length > 0
          implicitHeight: profCol.implicitHeight + Style.space(14)

          ColumnLayout {
            id: profCol
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            PlainText {
              Layout.fillWidth: true
              Layout.leftMargin: Style.space(4)
              text: strings.t("battery.powerMode")
              font.pixelSize: Style.font.caption
              font.bold: true
              color: root.subTextColor
            }

            Repeater {
              model: root.powerProfiles

              SubpageRow {
                required property string modelData
                glyph: modelData === "performance" ? "\u{F093A}" : (modelData === "power-saver" ? "\u{F007B}" : "\u{F04A2}")
                titleText: strings.t("battery.profile." + modelData)
                activeOn: root.activePowerProfile === modelData
                showCheck: root.activePowerProfile === modelData
                onClicked: root.setPowerProfile(modelData)
              }
            }
          }
        }
      }

      // Sub-view: Tahoe Edit Controls Mode
      ColumnLayout {
        id: editView
        width: parent.width
        visible: root.activeView === "edit"
        opacity: visible ? 1 : 0
        scale: visible ? 1 : 0.97
        spacing: Style.space(9)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        SubpageHeader {
          titleText: strings.t("edit.title")
        }

        PlainText {
          Layout.fillWidth: true
          text: strings.t("edit.hint")
          font.pixelSize: Style.font.caption
          color: root.subTextColor
        }

        GlassCard {
          Layout.fillWidth: true
          implicitHeight: editListCol.implicitHeight + Style.space(14)

          ColumnLayout {
            id: editListCol
            anchors.fill: parent
            anchors.margins: Style.space(7)
            spacing: Style.space(4)

            Repeater {
              model: Model.MODULE_IDS

              SubpageRow {
                required property string modelData
                readonly property bool isShown: root.moduleShown(modelData)
                glyph: isShown ? "\u{F0208}" : "\u{F0209}"
                titleText: strings.t("edit.mod." + modelData)
                subText: isShown ? strings.t("edit.visible") : strings.t("edit.hidden")
                activeOn: isShown
                showCheck: isShown
                onClicked: root.setModuleShown(modelData, !isShown)
              }
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          FooterLinkButton {
            glyph: "\u{F0450}"
            labelText: strings.t("edit.reset")
            onClicked: root.resetModuleConfig()
          }

          FooterLinkButton {
            glyph: "\u{F012C}"
            labelText: strings.t("done")
            onClicked: root.goBack()
          }
        }
      }
    }
  }
}
