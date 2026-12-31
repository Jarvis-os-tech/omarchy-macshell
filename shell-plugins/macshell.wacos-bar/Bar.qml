import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BarModel.js" as Model

Item {
  id: root

  // ── Host shell contract (kinds: ["bar"]) ───────────────────────────────────
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var barWidgetRegistry: null
  property var pluginRegistry: null
  property var barConfig: ({})
  property var shell: null
  property var manifest: null

  readonly property string position: "top"
  readonly property bool vertical: false
  readonly property int barTopMargin: Style.space(6)
  readonly property int sideMargin: Style.space(12)
  readonly property int pillHeight: Math.max(Style.bar.sizeHorizontal, Style.space(30))
  readonly property int barBottomGap: Style.space(4)
  readonly property int barSize: barTopMargin + pillHeight + barBottomGap
  readonly property int islandClearance: {
    var cfg = root.barConfig && Number(root.barConfig.islandClearance)
    return (cfg && isFinite(cfg) && cfg >= 0) ? Math.round(cfg) : Style.space(320)
  }
  readonly property string fontFamily: Style.font.family
  readonly property color foreground: Commons.Color.bar.text
  readonly property color barForeground: Commons.Color.bar.text
  readonly property color background: Commons.Color.bar.background
  readonly property color urgent: Commons.Color.urgent

  property bool barHidden: false
  property var activePopout: null
  property var screenBarSizes: ({})
  readonly property bool foregroundAnimationEnabled: false
  readonly property var hostedWidgetIds: [
    "macshell.wacos-spotlight",
    "macshell.wacos-control-center",
    "macshell.wacos-launchpad"
  ]
  // Live mounted bar-widget instances: [{ id, screenName, item }]
  property var hostedWidgets: []

  function barSizeFor(screenName) {
    return root.barHidden ? 0 : root.barSize
  }
  function drawn() { return true }
  function debugBarGeometry() { return [] }
  function widgetSpans() { return "" }
  function panelWidgetIdAt(section, index) { return "" }
  function cycleBackground() {}
  function showTooltip(target, text) {}
  function hideTooltip(target) {}
  function registerClickTarget(target) {}
  function unregisterClickTarget(target) {}
  function focusedScreenName() {
    var mon = Hyprland.focusedMonitor
    return mon ? String(mon.name || "") : ""
  }
  function registerHostedWidget(widgetId, screenName, item) {
    if (!item) return
    var next = []
    for (var i = 0; i < root.hostedWidgets.length; i++) {
      var e = root.hostedWidgets[i]
      if (!e || !e.item) continue
      if (e.id === widgetId && e.screenName === screenName) continue
      next.push(e)
    }
    next.push({ id: widgetId, screenName: screenName, item: item })
    root.hostedWidgets = next
  }
  function unregisterHostedWidget(widgetId, screenName) {
    var next = []
    for (var i = 0; i < root.hostedWidgets.length; i++) {
      var e = root.hostedWidgets[i]
      if (!e || !e.item) continue
      if (e.id === widgetId && e.screenName === screenName) continue
      next.push(e)
    }
    root.hostedWidgets = next
  }
  function findHostedWidget(pluginId) {
    var id = String(pluginId || "")
    if (!id) return null
    var preferred = root.focusedScreenName()
    var fallback = null
    for (var i = 0; i < root.hostedWidgets.length; i++) {
      var e = root.hostedWidgets[i]
      if (!e || e.id !== id || !e.item) continue
      if (preferred && e.screenName === preferred) return e.item
      if (!fallback) fallback = e.item
    }
    return fallback
  }
  function summonBarWidget(pluginId) {
    var item = root.findHostedWidget(pluginId)
    if (!item || typeof item.open !== "function") return false
    item.open()
    return true
  }
  function hideBarWidget(pluginId) {
    var item = root.findHostedWidget(pluginId)
    if (!item || typeof item.close !== "function") return false
    item.close()
    return true
  }
  function isBarWidgetOpen(pluginId) {
    var item = root.findHostedWidget(pluginId)
    return !!item && (item.opened === true || item.popupOpen === true)
  }
  function hostedWidgetComponent(pluginId) {
    if (!root.barWidgetRegistry) return null
    // Touch revision so bindings react when plugins finish registering.
    var _rev = root.barWidgetRegistry.revision
    var widgets = root.barWidgetRegistry.widgets
    var entry = widgets ? widgets[String(pluginId || "")] : null
    return (entry && entry.component) ? entry.component : null
  }
  function run(cmd) {
    if (cmd && String(cmd).length > 0) Quickshell.execDetached(["sh", "-c", String(cmd)])
  }
  function requestPopout(owner) {
    if (root.activePopout && root.activePopout !== owner && typeof root.activePopout.close === "function") {
      root.activePopout.close()
    }
    root.activePopout = owner
  }
  function releasePopout(owner) {
    if (root.activePopout === owner) root.activePopout = null
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // ── Reactive Theme Tokens (Tahoe/Sequoia Liquid Glass) ────────────────────
  readonly property bool isDarkSurface: Util.luminance(Commons.Color.background) < 0.5
  property color accentColor: Commons.Color.accent
  readonly property color onAccentInk: Util.luminance(Commons.Color.accent) > 0.42
    ? "#111318"
    : "#ffffff"
  property color glassFill: Util.alpha(
    Commons.Color.bar.background,
    root.isDarkSurface
      ? Math.min(Commons.Color.bar.background.a, 0.72)
      : Math.min(Commons.Color.bar.background.a, 0.80)
  )
  readonly property color glassHairline: Util.alpha(
    Commons.Color.bar.text,
    root.isDarkSurface ? 0.16 : 0.16
  )
  readonly property color hoverFill: Style.hoverFillFor(
    Commons.Color.bar.text,
    Commons.Color.accent,
    Commons.Color.bar.active
  )
  readonly property color activeMenuFill: Util.alpha(
    Commons.Color.accent,
    root.isDarkSurface ? 0.28 : 0.22
  )
  property color inkPrimary: Commons.Color.bar.text
  readonly property color inkSecondary: Util.alpha(Commons.Color.bar.text, 0.74)
  readonly property color inkIndigo: root.isDarkSurface ? "#7C7CFF" : "#5856D6"
  readonly property color specularTop: root.isDarkSurface
    ? Qt.rgba(1.0, 1.0, 1.0, 0.11)
    : Qt.rgba(1.0, 1.0, 1.0, 0.42)

  Behavior on accentColor { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  Behavior on glassFill { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  Behavior on inkPrimary { ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

  // ── Menu State ─────────────────────────────────────────────────────────────
  // "" | "apple" | "app" | "file" | "edit" | "view" | "window" | "help"
  // | "about" | "weather" | "wifi" | "bt" | "battery" | "trayMenu"
  property string openMenu: ""
  property string activeScreenName: ""
  property bool trayExpanded: false
  property var activeTrayItem: null

  function profileLabel(pname) {
    if (pname === "power-saver") return strings.t("status.battery.profile.power-saver")
    if (pname === "balanced") return strings.t("status.battery.profile.balanced")
    if (pname === "performance") return strings.t("status.battery.profile.performance")
    return pname
  }

  function closeMenus() {
    root.openMenu = ""
    root.activeTrayItem = null
  }

  function toggleMenu(name, screenName) {
    if (root.openMenu === name && root.activeScreenName === screenName) {
      root.closeMenus()
      return
    }
    root.activeScreenName = screenName || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "")
    root.openMenu = name
    if (name === "about" && !aboutProc.running) {
      root.aboutLoading = true
      aboutProc.running = true
    } else if (name === "battery" && !profilesProc.running) {
      profilesProc.running = true
    } else if (name === "weather" && root.weatherText.length === 0 && !weatherProc.running) {
      root.fetchWeather()
    }
  }

  // ── Clock (Minutes precision, zero idle polling) ──────────────────────────
  SystemClock {
    id: sysClock
    precision: SystemClock.Minutes
  }

  readonly property string clockText: sysClock.date.toLocaleString(
    Qt.locale(Commons.I18n.formatLocale),
    "ddd h:mm AP"
  )

  // ── Active Window / App Name (live from Wayland + Hyprland) ───────────────
  readonly property var activeToplevel: ToplevelManager.activeToplevel
  readonly property string activeAppId: {
    if (activeToplevel && activeToplevel.appId) return String(activeToplevel.appId)
    if (Hyprland.activeToplevel && Hyprland.activeToplevel.wayland && Hyprland.activeToplevel.wayland.appId) {
      return String(Hyprland.activeToplevel.wayland.appId)
    }
    return ""
  }
  readonly property string activeWindowTitle: {
    if (activeToplevel && activeToplevel.title) return String(activeToplevel.title)
    if (Hyprland.activeToplevel && Hyprland.activeToplevel.title) return String(Hyprland.activeToplevel.title)
    return ""
  }
  readonly property string activeAppName: Model.shortAppName(
    root.activeAppId,
    root.activeWindowTitle,
    strings.t("desktop")
  )

  // ── Bar Hide Flag (event-driven FileView) ─────────────────────────────────
  FileView {
    id: barOffFlag
    path: Quickshell.env("HOME") + "/.local/state/omarchy/toggles/bar-off"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.barHidden = true
    onLoadFailed: root.barHidden = false
  }

  // ── Focus / Do Not Disturb (event-driven first-party service) ─────────────
  readonly property var notificationService: root.shell && typeof root.shell.firstPartyServiceFor === "function"
    ? root.shell.firstPartyServiceFor("omarchy.notifications")
    : null
  readonly property bool dndActive: notificationService
    ? notificationService.doNotDisturb === true
    : root.dndFallback
  property bool dndFallback: false

  function toggleDnd() {
    if (root.notificationService && typeof root.notificationService.setDoNotDisturb === "function") {
      root.notificationService.setDoNotDisturb(!root.notificationService.doNotDisturb)
    } else {
      root.dndFallback = !root.dndFallback
      Util.execArgv(["omarchy-toggle-notification-silencing"])
    }
  }

  // ── Wi-Fi / Network (event-driven Quickshell.Networking) ──────────────────
  readonly property var networkDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wiredDevice: {
    for (var i = 0; i < networkDevices.length; i++) {
      if (networkDevices[i] && networkDevices[i].type === DeviceType.Wired) return networkDevices[i]
    }
    return null
  }
  readonly property var wifiDevice: {
    for (var i = 0; i < networkDevices.length; i++) {
      if (networkDevices[i] && networkDevices[i].type === DeviceType.Wifi) return networkDevices[i]
    }
    return null
  }
  readonly property var connectedWifi: {
    if (!wifiDevice || !wifiDevice.networks) return null
    var nets = wifiDevice.networks.values || []
    for (var i = 0; i < nets.length; i++) {
      if (nets[i] && nets[i].connected) return nets[i]
    }
    return null
  }
  readonly property string networkKind: {
    if (wiredDevice && wiredDevice.connected) return "ethernet"
    if (connectedWifi || (wifiDevice && wifiDevice.connected)) return "wifi"
    return "disconnected"
  }
  readonly property int wifiStrength: connectedWifi
    ? Math.round((connectedWifi.signalStrength || 0) * 100)
    : 0
  readonly property string networkIconGlyph: Model.wifiIcon(
    root.networkKind,
    Networking.wifiEnabled,
    root.wifiStrength
  )

  // ── Bluetooth (event-driven Quickshell.Bluetooth) ─────────────────────────
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property bool btPowered: btAdapter ? btAdapter.enabled === true : false
  readonly property var btDevices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var btConnectedDevices: {
    var out = []
    for (var i = 0; i < btDevices.length; i++) {
      if (btDevices[i] && btDevices[i].connected) out.push(btDevices[i])
    }
    return out
  }
  readonly property string btIconGlyph: Model.bluetoothIcon(
    !!root.btAdapter,
    root.btPowered,
    root.btConnectedDevices.length
  )

  // ── Audio / Volume (event-driven Quickshell.Services.Pipewire) ────────────
  readonly property var audioSink: Pipewire.defaultAudioSink
  PwObjectTracker {
    objects: root.audioSink ? [root.audioSink] : []
  }
  readonly property real audioVolume: audioSink && audioSink.audio ? audioSink.audio.volume : 0
  readonly property bool audioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
  readonly property bool audioHeadphones: {
    if (!audioSink) return false
    var txt = String(audioSink.name || "") + " " + String(audioSink.description || "")
    return /headphone|headset|airpod|earbud|bluez/i.test(txt)
  }
  readonly property string audioIconGlyph: Model.audioIcon(
    !!root.audioSink && !!root.audioSink.audio,
    root.audioMuted,
    root.audioVolume,
    root.audioHeadphones
  )

  function adjustVolume(delta) {
    if (root.audioSink && root.audioSink.audio) {
      root.audioSink.audio.volume = Math.max(0, Math.min(1.5, root.audioVolume + delta))
    } else {
      var step = delta > 0 ? "5%+" : "5%-"
      Util.execArgv(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", step])
    }
  }

  function toggleMute() {
    if (root.audioSink && root.audioSink.audio) {
      root.audioSink.audio.muted = !root.audioMuted
    } else {
      Util.execArgv(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
    }
  }

  // ── Battery (event-driven Quickshell.Services.UPower) ─────────────────────
  readonly property var batteryDevice: UPower.displayDevice
  readonly property bool hasBattery: !!batteryDevice && batteryDevice.isPresent === true
  readonly property real batteryFraction: hasBattery ? Math.max(0, Math.min(1, batteryDevice.percentage)) : 0
  readonly property int batteryPct: Math.round(batteryFraction * 100)
  readonly property bool batteryOnBattery: hasBattery && UPower.onBattery === true
  readonly property bool batteryFullyCharged: hasBattery && batteryDevice.state === UPowerDeviceState.FullyCharged
  readonly property string batteryIconGlyph: Model.batteryIcon(
    root.hasBattery,
    root.batteryFraction,
    root.batteryOnBattery,
    root.batteryFullyCharged
  )
  readonly property string batteryEtaText: {
    if (!root.hasBattery) return ""
    if (root.batteryOnBattery && batteryDevice.timeToEmpty > 0) {
      return strings.t("status.battery.timeRemaining").arg(Model.formatDurationSeconds(batteryDevice.timeToEmpty))
    }
    if (!root.batteryOnBattery && !root.batteryFullyCharged && batteryDevice.timeToFull > 0) {
      return strings.t("status.battery.timeToFull").arg(Model.formatDurationSeconds(batteryDevice.timeToFull))
    }
    return ""
  }

  property var powerProfiles: []
  property string activePowerProfile: ""

  Process {
    id: profilesProc
    command: ["omarchy-powerprofiles-list", "--active-state"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parsed = Model.parsePowerProfiles(this.text)
        root.powerProfiles = parsed.profiles
        root.activePowerProfile = parsed.active
      }
    }
  }

  // ── Keyboard Layout (event-driven Hyprland rawEvent + one-shot startup) ───
  property string kbdDeviceName: ""
  property string kbdLayoutFull: ""
  property int kbdLayoutCount: 0
  readonly property string kbdShortLabel: Model.shortLayout(root.kbdLayoutFull)

  Process {
    id: kbdQueryProc
    command: ["hyprctl", "devices", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        var info = Model.parseKeyboards(this.text)
        root.kbdDeviceName = info.name
        if (info.layout) root.kbdLayoutFull = info.layout
        root.kbdLayoutCount = info.count
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      if (event.name === "activelayout") {
        var parts = String(event.data || "").split(",")
        if (parts.length >= 2) {
          root.kbdDeviceName = parts[0].trim()
          root.kbdLayoutFull = parts.slice(1).join(",").trim()
        }
      }
    }
  }

  Component.onCompleted: {
    kbdQueryProc.running = true
  }

  function switchKeyboardLayout() {
    if (root.kbdDeviceName.length > 0) {
      Util.execArgv(["hyprctl", "switchxkblayout", root.kbdDeviceName, "next"])
    } else {
      Util.execArgv(["hyprctl", "switchxkblayout", "current", "next"])
    }
  }

  // ── Weather (strictly on-demand, ZERO background polling) ─────────────────
  property string weatherText: ""
  property string weatherCompactTemp: ""
  property bool weatherLoading: false
  property bool weatherFailed: false

  Process {
    id: weatherProc
    command: ["omarchy-weather-status"]
    stdout: StdioCollector {
      onStreamFinished: {
        var txt = Model.clampText(this.text, 96)
        root.weatherLoading = false
        if (txt.length > 0 && !/unavailable/i.test(txt)) {
          root.weatherText = txt
          root.weatherCompactTemp = Model.extractCompactTemp(txt)
          root.weatherFailed = false
        } else {
          root.weatherFailed = true
        }
      }
    }
    onExited: function(exitCode) {
      root.weatherLoading = false
      if (exitCode !== 0 && root.weatherText.length === 0) root.weatherFailed = true
    }
  }

  function fetchWeather() {
    if (weatherProc.running) return
    root.weatherLoading = true
    root.weatherFailed = false
    weatherProc.running = true
  }

  // ── About This Computer (lazy on-open, bounded read) ──────────────────────
  property bool aboutLoading: false
  property var aboutInfo: ({})

  Process {
    id: aboutProc
    command: [
      "sh", "-c",
      "printf 'os=%s\\n' \"$(. /etc/os-release 2>/dev/null && printf '%s' \"$PRETTY_NAME\" || echo Linux)\"; " +
      "printf 'kernel=%s\\n' \"$(uname -r 2>/dev/null)\"; " +
      "printf 'host=%s\\n' \"$(hostname 2>/dev/null)\"; " +
      "printf 'cpu=%s\\n' \"$(sed -n 's/^model name[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo 2>/dev/null | head -n 1)\"; " +
      "printf 'mem=%s\\n' \"$(free -h 2>/dev/null | awk '/^Mem:/{print $2}')\"; " +
      "printf 'uptime=%s\\n' \"$(uptime -p 2>/dev/null | sed 's/^up //')\""
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        root.aboutInfo = Model.parseKvLines(this.text)
        root.aboutLoading = false
      }
    }
    onExited: { root.aboutLoading = false }
  }

  // ── System Tray (event-driven Quickshell.Services.SystemTray) ─────────────
  readonly property var trayItems: SystemTray.items && SystemTray.items.values
    ? SystemTray.items.values
    : []

  QsMenuOpener {
    id: trayMenuOpener
    menu: root.activeTrayItem ? root.activeTrayItem.menu : null
  }

  // ── Safe Command / Cross-Plugin Trigger Helpers ───────────────────────────
  function execWithFallback(primaryBin, fallbackArgs) {
    // Positional args only — zero string interpolation.
    var argv = [
      "sh", "-c",
      "command -v \"$1\" >/dev/null 2>&1 && exec \"$1\"; shift; exec \"$@\"",
      "sh",
      primaryBin
    ]
    for (var i = 0; i < fallbackArgs.length; i++) argv.push(fallbackArgs[i])
    Util.execArgv(argv)
  }

  function focusWorkspace(id) {
    var safeId = Model.safeWorkspaceId(id)
    if (safeId <= 0) return
    Hyprland.dispatch("workspace " + safeId)
  }

  function openSpotlight() {
    root.closeMenus()
    var item = root.findHostedWidget("macshell.wacos-spotlight")
    if (item && typeof item.togglePanel === "function") {
      item.togglePanel()
    } else if (!root.summonBarWidget("macshell.wacos-spotlight")) {
      Util.execArgv(["omarchy-shell", "macshell.wacos-spotlight", "toggle"])
    }
  }

  function openControlCenter(viewName) {
    root.closeMenus()
    var item = root.findHostedWidget("macshell.wacos-control-center")
    if (viewName && viewName.length > 0) {
      if (item && "activeView" in item && typeof item.open === "function") {
        item.activeView = String(viewName)
        item.open()
      } else {
        Util.execArgv(["omarchy-shell", "macshell.wacos-control-center", "openView", String(viewName)])
      }
    } else if (item && typeof item.toggle === "function") {
      item.toggle()
    } else if (!root.summonBarWidget("macshell.wacos-control-center")) {
      Util.execArgv(["omarchy-shell", "macshell.wacos-control-center", "toggle"])
    }
  }

  function openLaunchpad() {
    root.closeMenus()
    var item = root.findHostedWidget("macshell.wacos-launchpad")
    if (item && typeof item.togglePanel === "function") {
      item.togglePanel()
    } else if (!root.summonBarWidget("macshell.wacos-launchpad")) {
      Util.execArgv(["omarchy-shell", "macshell.wacos-launchpad", "toggle"])
    }
  }

  function openOverlay(mode) {
    root.closeMenus()
    var m = String(mode || "")
    if (m === "missionControl" || m === "spaces" || m === "appSwitcher" || m === "notifications" || m === "power" || m === "assistant") {
      Util.execArgv(["omarchy-shell", "wacos-overlays", m])
    }
  }

  function openNotificationCenter() {
    root.closeMenus()
    Util.execArgv(["omarchy-shell", "wacos-overlays", "notifications"])
  }

  function openCalendarApp() {
    root.closeMenus()
    root.execWithFallback("wacos-calendar", ["omarchy-shell", "shell", "toggle", "omarchy.clock"])
  }

  function openSettings() {
    root.closeMenus()
    root.execWithFallback("wacos-settings", ["omarchy-menu", "setup"])
  }

  function openForceQuit() {
    root.closeMenus()
    root.execWithFallback("wacos-force-quit", ["omarchy-shell", "wacos-overlays", "appSwitcher"])
  }

  function stepWorkspace(delta) {
    var d = delta > 0 ? "+1" : "-1"
    Hyprland.dispatch("workspace e" + d)
  }

  function moveWindowNextSpace() {
    Hyprland.dispatch("movetoworkspace e+1")
  }

  // ── Menu Builders ──────────────────────────────────────────────────────────
  function buildMenuItems(name) {
    if (name === "apple") {
      var items = [
        { label: strings.t("apple.about"), icon: "\u{F02FC}", action: function() { root.toggleMenu("about", root.activeScreenName) } },
        { kind: "separator" },
        { label: strings.t("apple.settings"), icon: "\u{F0493}", shortcut: "⌘,", action: function() { root.openSettings() } },
        { label: strings.t("apple.update"), icon: "\u{F06B0}", action: function() { Util.execArgv(["omarchy-menu", "update"]) } },
        { label: strings.t("apple.launchpad"), icon: "\u{F003B}", action: function() { root.openLaunchpad() } },
        { kind: "separator" },
        { kind: "header", label: strings.t("apple.recent") }
      ]
      var tops = ToplevelManager.toplevels && ToplevelManager.toplevels.values
        ? ToplevelManager.toplevels.values
        : []
      var seen = {}
      var added = 0
      for (var i = 0; i < tops.length && added < 4; i++) {
        var tl = tops[i]
        if (!tl) continue
        var label = Model.shortAppName(tl.appId, tl.title, "")
        if (!label || seen[label]) continue
        seen[label] = true
        added++
        items.push({
          label: label,
          icon: "\u{F05AF}",
          action: (function(win) { return function() { if (win && typeof win.activate === "function") win.activate() } })(tl)
        })
      }
      if (added === 0) {
        items.push({ label: strings.t("apple.recent.empty"), itemDisabled: true })
      }
      items.push({ kind: "separator" })
      items.push({ label: strings.t("apple.forceQuit"), icon: "\u{F0156}", shortcut: "⌥⌘⎋", action: function() { root.openForceQuit() } })
      items.push({ kind: "separator" })
      items.push({ label: strings.t("apple.sleep"), icon: "\u{F04B2}", action: function() { Util.execArgv(["systemctl", "suspend"]) } })
      items.push({ label: strings.t("apple.restart"), icon: "\u{F0709}", action: function() { root.openOverlay("power") } })
      items.push({ label: strings.t("apple.shutdown"), icon: "\u{F0425}", destructive: true, action: function() { root.openOverlay("power") } })
      items.push({ kind: "separator" })
      items.push({ label: strings.t("apple.lock"), icon: "\u{F033E}", shortcut: "⌃⌘Q", action: function() { Util.execArgv(["omarchy-system-lock"]) } })
      items.push({ label: strings.t("apple.logout"), icon: "\u{F0343}", shortcut: "⇧⌘Q", action: function() { root.openOverlay("power") } })
      return items
    }

    if (name === "app") {
      return [
        { label: strings.t("app.about").arg(root.activeAppName), icon: "\u{F02FC}", action: function() { root.toggleMenu("about", root.activeScreenName) } },
        { kind: "separator" },
        { label: strings.t("app.hide"), icon: "\u{F05AF}", shortcut: "⌘M", action: function() { Util.execArgv([Quickshell.env("HOME") + "/.local/bin/wacos-genie", "minimize"]) } },
        { label: strings.t("app.zoom"), icon: "\u{F05AF}", shortcut: "⌃⌘F", action: function() { Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = \"maximized\" })") } },
        { label: strings.t("app.moveNext"), icon: "\u{F0142}", action: function() { root.moveWindowNextSpace() } },
        { kind: "separator" },
        { label: strings.t("app.forceQuit"), icon: "\u{F0156}", shortcut: "⌥⌘⎋", action: function() { root.openForceQuit() } },
        { label: strings.t("app.close"), icon: "\u{F0156}", shortcut: "⌘W", destructive: true, action: function() { Hyprland.dispatch("hl.dsp.window.close()") } }
      ]
    }

    if (name === "file") {
      return [
        { label: strings.t("file.newWindow"), icon: "\u{F05AF}", action: function() { root.openLaunchpad() } },
        { label: strings.t("file.newTerminal"), icon: "\u{F018D}", action: function() { Util.execArgv(["omarchy-launch-terminal"]) } },
        { label: strings.t("file.openFiles"), icon: "\u{F024B}", action: function() { root.execWithFallback("folio", ["xdg-open", Quickshell.env("HOME")]) } },
        { kind: "separator" },
        { label: strings.t("file.quickLook"), icon: "\u{F0349}", action: function() { Util.execArgv(["omarchy-shell", "macshell.wacos-spotlight", "openTab", "files"]) } },
        { kind: "separator" },
        { label: strings.t("file.screenshot"), icon: "\u{F049F}", action: function() { Util.execArgv(["omarchy-capture-region"]) } },
        { label: strings.t("file.record"), icon: "\u{F049F}", action: function() { Util.execArgv(["omarchy-capture-screenrecording"]) } }
      ]
    }

    if (name === "edit") {
      return [
        { label: strings.t("edit.spotlight"), icon: "\u{F0349}", shortcut: "⌘Space", action: function() { root.openSpotlight() } },
        { label: strings.t("edit.clipboard"), icon: "\u{F014C}", action: function() { Util.execArgv(["omarchy-shell", "macshell.wacos-spotlight", "openTab", "clipboard"]) } },
        { label: strings.t("edit.emoji"), icon: "\u{F01F5}", shortcut: "⌃⌘Space", action: function() { Util.execArgv(["omarchy-shell", "macshell.wacos-spotlight", "openTab", "emoji"]) } },
        { kind: "separator" },
        { label: strings.t("edit.assistant"), icon: "\u{F049F}", action: function() { root.openOverlay("assistant") } },
        { label: strings.t("edit.selectWorkspace"), icon: "\u{F0571}", action: function() { root.openOverlay("spaces") } }
      ]
    }

    if (name === "view") {
      return [
        { label: strings.t("view.missionControl"), icon: "\u{F0571}", shortcut: "⌃↑", action: function() { root.openOverlay("missionControl") } },
        { label: strings.t("view.spaces"), icon: "\u{F0571}", action: function() { root.openOverlay("spaces") } },
        { kind: "separator" },
        { label: strings.t("view.appearance"), icon: "\u{F050E}", action: function() { Util.execArgv(["omarchy-shell", "macshell.wacos-control-center", "toggle"]) } },
        { label: strings.t("view.nightLight"), icon: "\u{F0594}", action: function() { Util.execArgv(["omarchy-toggle-nightlight"]) } },
        { label: strings.t("view.gaps"), icon: "\u{F05AF}", action: function() { Util.execArgv(["omarchy-hyprland-window-gaps-toggle"]) } },
        { label: strings.t("view.widgets"), icon: "\u{F056E}", action: function() { Util.execArgv(["omarchy-shell", "macshell.wacos-widgets", "toggleGallery"]) } },
        { kind: "separator" },
        { label: strings.t("view.fullscreen"), icon: "\u{F05AF}", shortcut: "⌃⌘F", action: function() { Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = \"fullscreen\" })") } }
      ]
    }

    if (name === "window") {
      return [
        { label: strings.t("window.minimize"), icon: "\u{F05AF}", action: function() { Util.execArgv([Quickshell.env("HOME") + "/.local/bin/wacos-genie", "minimize"]) } },
        { label: strings.t("window.zoom"), icon: "\u{F05AF}", action: function() { Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = \"maximized\" })") } },
        { label: strings.t("window.center"), icon: "\u{F05AF}", action: function() { Hyprland.dispatch("hl.dsp.window.center()") } },
        { kind: "separator" },
        { label: strings.t("window.switcher"), icon: "\u{F0571}", shortcut: "⌘Tab", action: function() { root.openOverlay("appSwitcher") } },
        { label: strings.t("window.prevSpace"), icon: "\u{F0141}", action: function() { root.stepWorkspace(-1) } },
        { label: strings.t("window.nextSpace"), icon: "\u{F0142}", action: function() { root.stepWorkspace(1) } },
        { kind: "separator" },
        { label: strings.t("window.close"), icon: "\u{F0156}", shortcut: "⌘W", destructive: true, action: function() { Hyprland.dispatch("hl.dsp.window.close()") } }
      ]
    }

    if (name === "help") {
      return [
        { label: strings.t("help.keybindings"), icon: "\u{F030C}", action: function() { Util.execArgv(["omarchy-shell", "shell", "summon", "omarchy.menu", "{\"mode\":\"keybindings\"}"]) } },
        { label: strings.t("help.docs"), icon: "\u{F02D7}", action: function() { Util.execArgv(["omarchy-launch-manual"]) } },
        { kind: "separator" },
        { label: strings.t("help.reload"), icon: "\u{F0450}", action: function() { Util.execArgv(["omarchy-shell", "shell", "reloadPlugins"]) } },
        { kind: "separator" },
        { label: strings.t("help.about"), icon: "\u{F02FC}", action: function() { root.toggleMenu("about", root.activeScreenName) } }
      ]
    }

    if (name === "about") {
      var info = root.aboutInfo || {}
      var u = strings.t("about.unknown")
      if (root.aboutLoading) {
        return [{ label: strings.t("about.loading"), itemDisabled: true }]
      }
      return [
        { label: strings.t("about.os") + ": " + (info.os || u), icon: "\u{F0322}", itemDisabled: true },
        { label: strings.t("about.kernel") + ": " + (info.kernel || u), icon: "\u{F0493}", itemDisabled: true },
        { label: strings.t("about.cpu") + ": " + (info.cpu || u), icon: "\u{F0EE0}", itemDisabled: true },
        { label: strings.t("about.memory") + ": " + (info.mem || u), icon: "\u{F035B}", itemDisabled: true },
        { label: strings.t("about.host") + ": " + (info.host || u), icon: "\u{F02FC}", itemDisabled: true },
        { label: strings.t("about.uptime") + ": " + (info.uptime || u), icon: "\u{F0450}", itemDisabled: true },
        { kind: "separator" },
        { label: strings.t("about.moreInfo"), icon: "\u{F0493}", action: function() { root.openSettings() } }
      ]
    }

    if (name === "weather") {
      var wItems = []
      if (root.weatherLoading) {
        wItems.push({ label: strings.t("status.weather.loading"), icon: "\u{F0590}", itemDisabled: true })
      } else if (root.weatherText.length > 0) {
        wItems.push({ label: root.weatherText, icon: Model.weatherGlyph(root.weatherText), itemDisabled: true })
      } else if (root.weatherFailed) {
        wItems.push({ label: strings.t("status.weather.error"), icon: "\u{F0590}", itemDisabled: true })
      } else {
        wItems.push({ label: strings.t("status.weather.prompt"), icon: "\u{F0590}", itemDisabled: true })
      }
      wItems.push({ kind: "separator" })
      wItems.push({ label: strings.t("common.refresh"), icon: "\u{F0450}", action: function() { root.fetchWeather() } })
      return wItems
    }

    if (name === "wifi") {
      var wifiStatus = !Networking.wifiEnabled
        ? strings.t("status.wifi.disabled")
        : (root.networkKind === "ethernet"
          ? strings.t("status.wifi.ethernet")
          : (root.connectedWifi
            ? strings.t("status.wifi.connected").arg(Model.clampText(root.connectedWifi.ssid, 32))
            : strings.t("status.wifi.disconnected")))
      return [
        { label: wifiStatus, icon: root.networkIconGlyph, itemDisabled: true },
        { kind: "separator" },
        {
          label: Networking.wifiEnabled ? strings.t("status.wifi.turnOff") : strings.t("status.wifi.turnOn"),
          icon: Networking.wifiEnabled ? "\u{F092E}" : "\u{F0928}",
          action: function() { Util.execArgv(["omarchy-network-wifi", Networking.wifiEnabled ? "off" : "on"]) }
        },
        { label: strings.t("status.wifi.more"), icon: "\u{F0493}", action: function() { root.openControlCenter("wifi") } }
      ]
    }

    if (name === "bt") {
      var btList = [
        {
          label: root.btPowered ? strings.t("status.bluetooth.turnOff") : strings.t("status.bluetooth.turnOn"),
          icon: root.btPowered ? "\u{F00B2}" : "\u{F00AF}",
          action: function() { Util.execArgv(["omarchy-bluetooth-power", root.btPowered ? "off" : "on"]) }
        },
        { kind: "separator" }
      ]
      if (root.btConnectedDevices.length === 0) {
        btList.push({ label: root.btPowered ? strings.t("status.bluetooth.none") : strings.t("status.bluetooth.off"), itemDisabled: true })
      } else {
        for (var b = 0; b < root.btConnectedDevices.length && b < 6; b++) {
          var dev = root.btConnectedDevices[b]
          btList.push({
            label: Model.clampText(dev.name || dev.deviceName || dev.address, 28),
            icon: "\u{F00B1}",
            shortcut: strings.t("status.bluetooth.connected"),
            itemDisabled: true
          })
        }
      }
      btList.push({ kind: "separator" })
      btList.push({ label: strings.t("status.bluetooth.more"), icon: "\u{F0493}", action: function() { root.openControlCenter("bluetooth") } })
      return btList
    }

    if (name === "battery") {
      var stateStr = root.batteryFullyCharged
        ? strings.t("status.battery.full")
        : (root.batteryOnBattery ? strings.t("status.battery.onBattery") : strings.t("status.battery.charging"))
      var batItems = [
        { label: stateStr + " — " + Commons.I18n.formatNumber(root.batteryPct) + "%", icon: root.batteryIconGlyph, itemDisabled: true }
      ]
      if (root.batteryEtaText.length > 0) {
        batItems.push({ label: root.batteryEtaText, itemDisabled: true })
      }
      if (root.powerProfiles.length > 0) {
        batItems.push({ kind: "separator" })
        batItems.push({ kind: "header", label: strings.t("status.battery.profile") })
        for (var p = 0; p < root.powerProfiles.length; p++) {
          var pname = root.powerProfiles[p]
          if (!Model.isAllowedProfile(pname)) continue
          batItems.push({
            label: root.profileLabel(pname),
            checked: root.activePowerProfile === pname,
            action: (function(chosen) {
              return function() { Util.execArgv(["omarchy-powerprofiles-set", chosen]) }
            })(pname)
          })
        }
      }
      batItems.push({ kind: "separator" })
      batItems.push({ label: strings.t("common.settings"), icon: "\u{F0493}", action: function() { root.openControlCenter("battery") } })
      return batItems
    }

    if (name === "trayMenu") {
      var children = trayMenuOpener.children && trayMenuOpener.children.values
        ? trayMenuOpener.children.values
        : []
      var tm = []
      for (var t = 0; t < children.length && t < 24; t++) {
        var entry = children[t]
        if (!entry) continue
        if (entry.isSeparator) {
          tm.push({ kind: "separator" })
        } else {
          tm.push({
            label: Model.clampText(entry.text, 34),
            checked: entry.checkState === Qt.Checked,
            itemDisabled: entry.enabled === false,
            action: (function(e) {
              return function() {
                if (e && typeof e.triggered === "function") e.triggered()
              }
            })(entry)
          })
        }
      }
      if (tm.length === 0) {
        tm.push({ label: strings.t("tray.empty"), itemDisabled: true })
      }
      return tm
    }

    return []
  }

  // ── IPC Handler ────────────────────────────────────────────────────────────
  IpcHandler {
    target: "wacos-bar"
    function openAppleMenu(): void { root.toggleMenu("apple", root.activeScreenName) }
    function openCalendar(): void { root.openCalendarApp() }
    function openControlCenter(): void { root.openControlCenter("") }
    function openSpotlight(): void { root.openSpotlight() }
    function openWeather(): void { root.toggleMenu("weather", root.activeScreenName) }
    function toggleTray(): void { root.trayExpanded = !root.trayExpanded }
    function closeMenus(): void { root.closeMenus() }
    function status(): string {
      return JSON.stringify({
        openMenu: root.openMenu,
        activeApp: root.activeAppName,
        dnd: root.dndActive,
        network: root.networkKind,
        battery: root.hasBattery ? root.batteryPct : -1,
        trayCount: root.trayItems.length
      })
    }
  }

  // ── Per-Screen Split Liquid-Glass Menu Bar Window ──────────────────────────
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: barWindow
      required property var modelData
      screen: modelData
      visible: !root.barHidden

      color: "transparent"
      WlrLayershell.namespace: "wacos.bar"
      WlrLayershell.layer: WlrLayer.Top
      anchors { top: true; left: true; right: true }
      implicitHeight: root.barSize
      exclusionMode: root.barHidden ? ExclusionMode.Ignore : ExclusionMode.Auto

      Binding {
        target: barWindow.contentItem
        property: "LayoutMirroring.enabled"
        value: Commons.I18n.rightToLeft
      }
      Binding {
        target: barWindow.contentItem
        property: "LayoutMirroring.childrenInherit"
        value: true
      }

      readonly property string screenName: modelData ? String(modelData.name || "") : ""
      readonly property int maxSidePillWidth: barWindow.width > 0
        ? Math.max(Style.space(180), Math.floor((barWindow.width - root.islandClearance) / 2) - root.sideMargin)
        : Style.space(468)
      readonly property bool showGlobalMenus: barWindow.maxSidePillWidth >= Style.space(380)
      readonly property bool showWorkspaceDots: true
      readonly property bool isThisScreenMenu: root.activeScreenName === barWindow.screenName || (root.activeScreenName === "" && barWindow.screenName === (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""))

      property Item tipAnchor: null
      property string tipText: ""

      function showTip(item, text) {
        if (root.openMenu.length > 0 || !text) {
          barWindow.tipAnchor = null
          barWindow.tipText = ""
          return
        }
        barWindow.tipAnchor = item
        barWindow.tipText = String(text)
      }
      function hideTip(item) {
        if (barWindow.tipAnchor === item) {
          barWindow.tipAnchor = null
          barWindow.tipText = ""
        }
      }

      mask: Region {
        item: leftPill
        Region { item: rightPill }
      }

      // Reusable compact menu-bar text button (File/Edit/View/Window/Help)
      component MenuTextBtn: Rectangle {
        id: mBtn
        property string menuKey: ""
        property string label: ""
        property bool isBold: false
        property int maxLabelWidth: Style.space(160)
        readonly property bool isActive: barWindow.isThisScreenMenu && root.openMenu === mBtn.menuKey

        Layout.preferredWidth: Math.min(mLbl.implicitWidth + Style.space(12), mBtn.maxLabelWidth)
        Layout.preferredHeight: Style.space(22)
        radius: height / 2
        color: mBtn.isActive
          ? root.activeMenuFill
          : (mMouse.containsMouse ? root.hoverFill : "transparent")

        Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        Text {
          id: mLbl
          anchors.centerIn: parent
          width: Math.min(implicitWidth, mBtn.maxLabelWidth - Style.space(10))
          textFormat: Text.PlainText
          text: mBtn.label
          color: mBtn.isActive ? root.inkPrimary : (mBtn.isBold ? root.inkPrimary : root.inkSecondary)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.weight: mBtn.isBold ? Font.Bold : Font.Medium
          elide: Text.ElideRight
        }

        MouseArea {
          id: mMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggleMenu(mBtn.menuKey, barWindow.screenName)
        }
      }

      // Reusable compact status icon button
      component StatusIconBtn: Rectangle {
        id: sBtn
        property string glyph: ""
        property string label: ""
        property color iconColor: root.inkPrimary
        property bool isActive: false
        property bool showActiveBg: false
        property string tipLabel: ""
        signal triggered(int mouseButton)
        signal scrolled(int deltaY)

        Layout.preferredWidth: sRow.implicitWidth + (sBtn.label.length > 0 ? Style.space(12) : Style.space(10))
        Layout.preferredHeight: Style.space(22)
        radius: height / 2
        color: sBtn.showActiveBg
          ? root.activeMenuFill
          : (sMouse.containsMouse ? root.hoverFill : "transparent")

        Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

        RowLayout {
          id: sRow
          anchors.centerIn: parent
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            text: sBtn.glyph
            color: sBtn.isActive ? root.inkIndigo : sBtn.iconColor
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Text {
            visible: sBtn.label.length > 0
            textFormat: Text.PlainText
            text: sBtn.label
            color: root.inkPrimary
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.weight: Font.Medium
          }
        }

        MouseArea {
          id: sMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
          cursorShape: Qt.PointingHandCursor
          onClicked: function(ev) { barWindow.hideTip(sBtn); sBtn.triggered(ev.button) }
          onWheel: function(ev) { sBtn.scrolled(ev.angleDelta.y) }
          onContainsMouseChanged: {
            if (containsMouse && sBtn.tipLabel.length > 0) barWindow.showTip(sBtn, sBtn.tipLabel)
            else barWindow.hideTip(sBtn)
          }
        }
      }

      // ── LEFT PILL: Apple Menu + Active App + Global Menus + Workspaces ─────
      Rectangle {
        id: leftPill
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: root.barTopMargin
        anchors.leftMargin: root.sideMargin
        height: root.pillHeight
        width: Math.min(leftRow.implicitWidth + Style.space(16), barWindow.maxSidePillWidth)
        radius: height / 2
        color: root.glassFill
        border.width: 1
        border.color: root.glassHairline
        clip: true

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Math.max(0, height / 2)
          gradient: Gradient {
            GradientStop { position: 0.0; color: root.specularTop }
            GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.0) }
          }
        }

        RowLayout {
          id: leftRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.space(6)
          anchors.rightMargin: Style.space(10)
          spacing: Style.space(2)

          // Apple / System logo button
          Rectangle {
            id: appleBtn
            Layout.preferredWidth: Style.space(26)
            Layout.preferredHeight: Style.space(22)
            radius: height / 2
            color: (barWindow.isThisScreenMenu && root.openMenu === "apple")
              ? root.activeMenuFill
              : (appleMouse.containsMouse ? root.hoverFill : "transparent")

            Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "\ue900"
              color: root.inkPrimary
              font.family: "omarchy"
              font.pixelSize: Style.font.icon
            }

            MouseArea {
              id: appleMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: { barWindow.hideTip(appleBtn); root.toggleMenu("apple", barWindow.screenName) }
              onContainsMouseChanged: {
                if (containsMouse) barWindow.showTip(appleBtn, strings.t("menu.apple.tooltip"))
                else barWindow.hideTip(appleBtn)
              }
            }
          }

          // Active app bold name
          MenuTextBtn {
            id: appMenuBtn
            menuKey: "app"
            label: root.activeAppName
            isBold: true
            maxLabelWidth: Style.space(132)

            HoverHandler {
              onHoveredChanged: {
                if (hovered) barWindow.showTip(appMenuBtn, strings.t("menu.app.tooltip"))
                else barWindow.hideTip(appMenuBtn)
              }
            }
          }

          // Compact global macOS menus (File / Edit / View / Window / Help)
          MenuTextBtn {
            id: fileMenuBtn
            visible: barWindow.showGlobalMenus
            menuKey: "file"
            label: strings.t("menu.file")
          }
          MenuTextBtn {
            id: editMenuBtn
            visible: barWindow.showGlobalMenus
            menuKey: "edit"
            label: strings.t("menu.edit")
          }
          MenuTextBtn {
            id: viewMenuBtn
            visible: barWindow.showGlobalMenus
            menuKey: "view"
            label: strings.t("menu.view")
          }
          MenuTextBtn {
            id: windowMenuBtn
            visible: barWindow.showGlobalMenus
            menuKey: "window"
            label: strings.t("menu.window")
          }
          MenuTextBtn {
            id: helpMenuBtn
            visible: barWindow.showGlobalMenus
            menuKey: "help"
            label: strings.t("menu.help")
          }

          Rectangle {
            visible: barWindow.showWorkspaceDots
            Layout.alignment: Qt.AlignVCenter
            Layout.leftMargin: Style.space(4)
            Layout.rightMargin: Style.space(4)
            Layout.preferredWidth: 1
            Layout.preferredHeight: Style.space(13)
            color: root.glassHairline
          }

          // Subtle Hyprland workspace indicators
          RowLayout {
            visible: barWindow.showWorkspaceDots
            spacing: Style.space(3)

            Repeater {
              model: Hyprland.workspaces
              delegate: Rectangle {
                id: wsPill
                required property var modelData
                readonly property bool isFocused: modelData.focused === true
                visible: modelData.id > 0 && modelData.id <= 9
                Layout.preferredWidth: isFocused ? Style.space(18) : Style.space(14)
                Layout.preferredHeight: Style.space(16)
                radius: height / 2
                color: isFocused
                  ? root.accentColor
                  : (wsMouse.containsMouse ? root.hoverFill : "transparent")
                border.width: isFocused ? 0 : 1
                border.color: root.glassHairline

                Behavior on Layout.preferredWidth { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: String(wsPill.modelData.id)
                  color: wsPill.isFocused ? root.onAccentInk : root.inkSecondary
                  font.family: Style.font.family
                  font.pixelSize: Math.max(9, Style.font.bodySmall - 1)
                  font.weight: wsPill.isFocused ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                  id: wsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.focusWorkspace(wsPill.modelData.id)
                }
              }
            }
          }
        }
      }

      // ── RIGHT PILL: Tray Drawer + Status Icons + Spotlight + CC + Clock ───
      Rectangle {
        id: rightPill
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: root.barTopMargin
        anchors.rightMargin: root.sideMargin
        height: root.pillHeight
        width: Math.min(rightRow.implicitWidth + Style.space(14), barWindow.maxSidePillWidth)
        radius: height / 2
        color: root.glassFill
        border.width: 1
        border.color: root.glassHairline
        clip: true

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Math.max(0, height / 2)
          gradient: Gradient {
            GradientStop { position: 0.0; color: root.specularTop }
            GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.0) }
          }
        }

        RowLayout {
          id: rightRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.space(6)
          anchors.rightMargin: Style.space(8)
          spacing: Style.space(1)

          // System Tray collapsible drawer
          Item {
            id: trayDrawerClip
            visible: root.trayItems.length > 0 && root.trayExpanded
            clip: true
            Layout.preferredHeight: Style.space(22)
            Layout.preferredWidth: root.trayExpanded ? trayIconsRow.implicitWidth : 0
            opacity: root.trayExpanded ? 1.0 : 0.0

            Behavior on Layout.preferredWidth {
              NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
            }
            Behavior on opacity {
              NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }

            RowLayout {
              id: trayIconsRow
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              Repeater {
                model: root.trayItems
                delegate: Rectangle {
                  id: trayBtn
                  required property var modelData
                  Layout.preferredWidth: Style.space(22)
                  Layout.preferredHeight: Style.space(22)
                  radius: height / 2
                  color: tMouse.containsMouse ? root.hoverFill : "transparent"

                  Image {
                    anchors.centerIn: parent
                    width: Style.space(14)
                    height: Style.space(14)
                    source: trayBtn.modelData && trayBtn.modelData.icon ? trayBtn.modelData.icon : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: status === Image.Ready
                  }

                  Text {
                    anchors.centerIn: parent
                    visible: !trayBtn.modelData || !trayBtn.modelData.icon
                    textFormat: Text.PlainText
                    text: "\u{F0765}"
                    color: root.inkSecondary
                    font.family: Style.font.family
                    font.pixelSize: Style.font.bodySmall
                  }

                  MouseArea {
                    id: tMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(ev) {
                      var item = trayBtn.modelData
                      if (!item) return
                      if (ev.button === Qt.RightButton || item.onlyMenu) {
                        root.activeTrayItem = item
                        root.toggleMenu("trayMenu", barWindow.screenName)
                      } else if (typeof item.activate === "function") {
                        item.activate()
                      }
                    }
                  }
                }
              }
            }
          }

          StatusIconBtn {
            id: trayToggleBtn
            visible: root.trayItems.length > 0
            glyph: root.trayExpanded ? "\u{F0142}" : "\u{F0141}"
            showActiveBg: root.trayExpanded
            tipLabel: strings.tn("tray.tooltip", root.trayItems.length).arg(Commons.I18n.formatNumber(root.trayItems.length))
            onTriggered: function() { root.trayExpanded = !root.trayExpanded }
          }

          // Focus / Do Not Disturb indicator
          StatusIconBtn {
            id: dndBtn
            glyph: root.dndActive ? "\u{F0594}" : "\u{F009A}"
            isActive: root.dndActive
            tipLabel: root.dndActive ? strings.t("status.dnd.on") : strings.t("status.dnd.off")
            onTriggered: function() { root.toggleDnd() }
          }

          // Weather (strictly on-demand fetch on click)
          StatusIconBtn {
            id: weatherBtn
            glyph: Model.weatherGlyph(root.weatherText)
            label: root.weatherCompactTemp
            tipLabel: root.weatherText.length > 0 ? root.weatherText : strings.t("status.weather.tooltip")
            showActiveBg: barWindow.isThisScreenMenu && root.openMenu === "weather"
            onTriggered: function() { root.toggleMenu("weather", barWindow.screenName) }
          }

          // Wi-Fi / Network
          StatusIconBtn {
            id: wifiBtn
            glyph: root.networkIconGlyph
            tipLabel: strings.t("status.wifi.tooltip")
            showActiveBg: barWindow.isThisScreenMenu && root.openMenu === "wifi"
            onTriggered: function(mb) {
              if (mb === Qt.RightButton) root.openControlCenter("wifi")
              else root.toggleMenu("wifi", barWindow.screenName)
            }
          }

          // Bluetooth
          StatusIconBtn {
            id: btBtn
            visible: !!root.btAdapter
            glyph: root.btIconGlyph
            isActive: root.btConnectedDevices.length > 0
            tipLabel: strings.t("status.bluetooth.tooltip")
            showActiveBg: barWindow.isThisScreenMenu && root.openMenu === "bt"
            onTriggered: function(mb) {
              if (mb === Qt.RightButton) root.openControlCenter("bluetooth")
              else root.toggleMenu("bt", barWindow.screenName)
            }
          }

          // Audio / Volume
          StatusIconBtn {
            id: audioBtn
            glyph: root.audioIconGlyph
            tipLabel: root.audioMuted
              ? strings.t("status.audio.muted")
              : strings.t("status.audio.tooltip").arg(Commons.I18n.formatNumber(Math.round(root.audioVolume * 100)))
            onTriggered: function(mb) {
              if (mb === Qt.RightButton) root.toggleMute()
              else root.openControlCenter("sound")
            }
            onScrolled: function(dy) {
              if (dy > 0) root.adjustVolume(0.05)
              else if (dy < 0) root.adjustVolume(-0.05)
            }
          }

          // Keyboard layout (shown when multiple layouts exist)
          StatusIconBtn {
            id: kbdBtn
            visible: root.kbdLayoutCount > 1 && root.kbdShortLabel.length > 0
            glyph: "\u{F030C}"
            label: root.kbdShortLabel
            tipLabel: strings.t("status.keyboard.tooltip").arg(root.kbdLayoutFull)
            onTriggered: function() { root.switchKeyboardLayout() }
          }

          // Battery (% + charging icon)
          StatusIconBtn {
            id: batteryBtn
            visible: root.hasBattery
            glyph: root.batteryIconGlyph
            label: Commons.I18n.formatNumber(root.batteryPct) + "%"
            tipLabel: strings.t("status.battery.tooltip").arg(Commons.I18n.formatNumber(root.batteryPct))
            iconColor: (root.batteryOnBattery && root.batteryPct <= 15) ? Commons.Color.urgent : root.inkPrimary
            showActiveBg: barWindow.isThisScreenMenu && root.openMenu === "battery"
            onTriggered: function() { root.toggleMenu("battery", barWindow.screenName) }
          }

          // Spotlight Search trigger
          StatusIconBtn {
            id: spotlightBtn
            glyph: "\u{F0349}"
            tipLabel: strings.t("status.spotlight.tooltip")
            onTriggered: function() { root.openSpotlight() }
          }

          // Control Center trigger
          StatusIconBtn {
            id: ccBtn
            glyph: "\u{F1542}"
            tipLabel: strings.t("status.controls.tooltip")
            onTriggered: function(mb) {
              if (mb === Qt.RightButton) root.openControlCenter("edit")
              else root.openControlCenter("")
            }
          }

          Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.leftMargin: Style.space(3)
            Layout.rightMargin: Style.space(3)
            Layout.preferredWidth: 1
            Layout.preferredHeight: Style.space(13)
            color: root.glassHairline
          }

          // Clock / Date (left: Notification Center, right: Calendar app)
          Rectangle {
            id: clockBtn
            Layout.preferredWidth: clockLabel.implicitWidth + Style.space(12)
            Layout.preferredHeight: Style.space(22)
            radius: height / 2
            color: clockMouse.containsMouse ? root.hoverFill : "transparent"

            Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

            Text {
              id: clockLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.clockText
              color: root.inkPrimary
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.weight: Font.Medium
            }

            MouseArea {
              id: clockMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              cursorShape: Qt.PointingHandCursor
              onClicked: function(ev) {
                barWindow.hideTip(clockBtn)
                if (ev.button === Qt.RightButton) root.openCalendarApp()
                else root.openNotificationCenter()
              }
              onContainsMouseChanged: {
                if (containsMouse) barWindow.showTip(clockBtn, strings.t("status.clock.tooltip"))
                else barWindow.hideTip(clockBtn)
              }
            }
          }
        }
      }

      // ── Hosted bar-widget anchors (IPC + PopupCard positioning) ────────────
      // Mounts bar-widget-only WacOS plugins invisibly anchored near the right
      // pill so their ShellIpc handlers and shell.summon/toggle work under
      // macshell.wacos-bar without duplicating icons on the menu bar.
      Item {
        id: hostedWidgetHost
        anchors.top: rightPill.top
        anchors.right: rightPill.right
        anchors.rightMargin: Style.space(28)
        width: 1
        height: root.pillHeight
        opacity: 0

        Repeater {
          model: root.hostedWidgetIds
          delegate: Loader {
            id: hostedLoader
            required property string modelData
            anchors.fill: parent
            sourceComponent: root.hostedWidgetComponent(modelData)

            onLoaded: {
              if (!item) return
              if ("bar" in item) item.bar = root
              if ("moduleName" in item) item.moduleName = modelData
              if ("settings" in item) item.settings = ({})
              if ("fixedEdge" in item) item.fixedEdge = "end"
              root.registerHostedWidget(modelData, barWindow.screenName, item)
            }
            onStatusChanged: {
              if (status === Loader.Null || status === Loader.Error) {
                root.unregisterHostedWidget(modelData, barWindow.screenName)
              }
            }
            Component.onDestruction: {
              root.unregisterHostedWidget(modelData, barWindow.screenName)
            }
          }
        }
      }

      // ── Anchored Liquid-Glass Dropdown Menus ───────────────────────────────
      MenuPopup {
        id: leftMenuPopup
        hostBar: root
        alignRight: false
        anchorItem: {
          if (root.openMenu === "apple" || root.openMenu === "about") return appleBtn
          if (root.openMenu === "app") return appMenuBtn
          if (root.openMenu === "file") return fileMenuBtn
          if (root.openMenu === "edit") return editMenuBtn
          if (root.openMenu === "view") return viewMenuBtn
          if (root.openMenu === "window") return windowMenuBtn
          if (root.openMenu === "help") return helpMenuBtn
          return appleBtn
        }
        menuOpen: barWindow.isThisScreenMenu && (
          root.openMenu === "apple" || root.openMenu === "about" || root.openMenu === "app"
          || root.openMenu === "file" || root.openMenu === "edit" || root.openMenu === "view"
          || root.openMenu === "window" || root.openMenu === "help"
        )
        cardWidth: root.openMenu === "about" ? Style.space(300) : Style.space(248)
        headerTitle: root.openMenu === "about" ? strings.t("about.title") : ""
        headerSubtitle: root.openMenu === "about" ? strings.t("about.subtitle") : ""
        items: menuOpen ? root.buildMenuItems(root.openMenu) : []
        onDismissRequested: root.closeMenus()
      }

      MenuPopup {
        id: rightMenuPopup
        hostBar: root
        alignRight: true
        anchorItem: {
          if (root.openMenu === "weather") return weatherBtn
          if (root.openMenu === "wifi") return wifiBtn
          if (root.openMenu === "bt") return btBtn
          if (root.openMenu === "battery") return batteryBtn
          if (root.openMenu === "trayMenu") return trayToggleBtn
          return wifiBtn
        }
        menuOpen: barWindow.isThisScreenMenu && (
          root.openMenu === "weather" || root.openMenu === "wifi"
          || root.openMenu === "bt" || root.openMenu === "battery"
          || root.openMenu === "trayMenu"
        )
        cardWidth: root.openMenu === "weather" ? Style.space(276) : Style.space(252)
        headerTitle: {
          if (root.openMenu === "weather") return strings.t("status.weather")
          if (root.openMenu === "wifi") return strings.t("status.wifi")
          if (root.openMenu === "bt") return strings.t("status.bluetooth")
          if (root.openMenu === "battery") return strings.t("status.battery")
          if (root.openMenu === "trayMenu") return Model.cleanTrayTitle(root.activeTrayItem, strings.t("tray.fallbackName"))
          return ""
        }
        headerSubtitle: root.openMenu === "weather" ? strings.t("status.weather.disclosure") : ""
        items: menuOpen ? root.buildMenuItems(root.openMenu) : []
        onDismissRequested: root.closeMenus()
      }

      // ── Hover Tooltip (non-clipping PopupWindow, zero timers) ──────────────
      PopupWindow {
        id: barTip
        visible: barWindow.tipAnchor !== null && barWindow.tipText.length > 0 && root.openMenu.length === 0
        color: "transparent"
        mask: Region {}
        implicitWidth: Math.min(Style.space(300), tipLabel.implicitWidth + Style.space(18))
        implicitHeight: tipLabel.implicitHeight + Style.space(10)

        anchor {
          window: barWindow
          adjustment: PopupAdjustment.Slide
          edges: Edges.Top | Edges.Left
          gravity: Edges.Bottom | Edges.Right
          rect.width: 1
          rect.height: 1
          onAnchoring: {
            var target = barWindow.tipAnchor
            if (!target) return
            var pt = barWindow.contentItem.mapFromItem(target, target.width / 2 - barTip.implicitWidth / 2, target.height + Style.space(8))
            var margin = Style.space(8)
            var cx = Math.max(margin, Math.min(pt.x, barWindow.width - barTip.implicitWidth - margin))
            // qmllint disable unresolved-type
            barTip.anchor.rect.x = Math.round(cx)
            barTip.anchor.rect.y = Math.round(root.barSize)
            // qmllint enable unresolved-type
          }
        }

        Rectangle {
          anchors.fill: parent
          radius: Style.space(8)
          color: Commons.Color.tooltip.background
          border.width: 1
          border.color: Commons.Color.tooltip.border

          Text {
            id: tipLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: barWindow.tipText
            color: Commons.Color.tooltip.text
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }
      }
    }
  }
}
