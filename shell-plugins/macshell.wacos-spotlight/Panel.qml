import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "SpotlightSmart.js" as Smart
import "EmojiData.js" as EmojiData

Panel {
  id: root
  moduleName: "macshell.wacos-spotlight"
  ipcTarget: "macshell.wacos-spotlight"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  // Tab keys matching WacOS Tahoe Spotlight categories
  readonly property var tabSpecs: [
    { key: "all", glyph: "\u{F0349}", labelKey: "tab.all" },
    { key: "apps", glyph: "\u{F003B}", labelKey: "tab.apps" },
    { key: "files", glyph: "\u{F024B}", labelKey: "tab.files" },
    { key: "actions", glyph: "\u{F040A}", labelKey: "tab.actions" },
    { key: "clipboard", glyph: "\u{F014C}", labelKey: "tab.clipboard" },
    { key: "emoji", glyph: "\u{F01F5}", labelKey: "tab.emoji" }
  ]

  property string activeTab: "all"
  property string queryText: ""
  property int selectedIndex: 0
  property int emojiSelectedIndex: 0
  property var results: []
  property var emojiResults: []
  property var fileResults: []
  property var clipboardEntries: []
  property bool clipboardLoaded: false
  property string clipboardSource: "none"
  property bool fileSearching: false
  property string pendingFileQuery: ""
  property string lastFileQuery: ""
  property string runningFileQuery: ""
  property string copiedNotice: ""

  readonly property string homeDir: String(Quickshell.env("HOME") || "")
  readonly property string omarchyClipboardPath: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/omarchy/clipboard-history.json"

  readonly property color panelText: Commons.Color.popups.text
  readonly property color panelBg: Commons.Color.popups.background
  readonly property color panelAccent: Commons.Color.accent
  readonly property bool isDarkSurface: Util.luminance(panelBg) < 0.5
  readonly property color subtleTint: Qt.rgba(panelText.r, panelText.g, panelText.b, isDarkSurface ? 0.08 : 0.06)
  readonly property color glassHairline: Qt.rgba(panelText.r, panelText.g, panelText.b, isDarkSurface ? 0.14 : 0.12)
  readonly property color specularTop: Qt.rgba(1, 1, 1, isDarkSurface ? 0.12 : 0.35)
  readonly property int rowRadius: Style.cornerRadius > 0 ? Math.max(Style.space(8), Style.cornerRadius) : 0
  readonly property int pillRadius: Style.cornerRadius > 0 ? Math.max(Style.space(12), Style.cornerRadius + Style.space(4)) : 0
  readonly property int emojiCols: 8
  readonly property int maxClipboardItems: 60
  readonly property int maxFileItems: 20

  readonly property var currentSelection: {
    if (activeTab === "emoji") {
      if (emojiSelectedIndex >= 0 && emojiSelectedIndex < emojiResults.length) {
        var em = emojiResults[emojiSelectedIndex]
        var niceName = em.name ? (em.name.charAt(0).toUpperCase() + em.name.slice(1)) : em.emoji
        return {
          kind: "emoji",
          emoji: em.emoji,
          title: niceName,
          subtitle: strings.t("emoji.subtitle"),
          categoryLabel: strings.t(EmojiData.categoryLabelKey(em.cat)),
          detail: strings.t("emoji.subtitle"),
          glyph: em.emoji,
          iconPath: "",
          filePath: "",
          parentDir: "",
          copyText: em.emoji,
          previewText: strings.t("emoji.subtitle"),
          swatchHex: ""
        }
      }
      return null
    }
    if (selectedIndex >= 0 && selectedIndex < results.length) return results[selectedIndex]
    return null
  }

  function normalizeTab(tabName) {
    var key = String(tabName || "all").toLowerCase()
    for (var i = 0; i < tabSpecs.length; i++) {
      if (tabSpecs[i].key === key) return key
    }
    return "all"
  }

  function setActiveTab(tabName) {
    var next = normalizeTab(tabName)
    if (activeTab === next) return
    activeTab = next
    selectedIndex = 0
    emojiSelectedIndex = 0
    if (next === "clipboard") ensureClipboardLoaded()
    if (next === "files") scheduleFileSearch(queryText)
    rebuildResults()
    Qt.callLater(focusSearchField)
  }

  function cycleTab(delta) {
    var idx = 0
    for (var i = 0; i < tabSpecs.length; i++) {
      if (tabSpecs[i].key === activeTab) { idx = i; break }
    }
    var next = (idx + delta) % tabSpecs.length
    if (next < 0) next += tabSpecs.length
    setActiveTab(tabSpecs[next].key)
  }

  function resetFileSearch() {
    fileSearchTimer.stop()
    pendingFileQuery = ""
    lastFileQuery = ""
    runningFileQuery = ""
    fileSearching = false
    if (fileSearchProcess.running) fileSearchProcess.running = false
    fileResults = []
  }

  function scheduleFileSearch(rawQuery) {
    var trimmed = String(rawQuery || "").trim()
    if (activeTab !== "all" && activeTab !== "files") return
    if (trimmed.length < 2 || trimmed.charAt(0) === "=") {
      var hadFiles = fileResults.length > 0 || fileSearching
      resetFileSearch()
      if (hadFiles) rebuildResults()
      return
    }
    pendingFileQuery = trimmed
    fileSearching = true
    fileSearchTimer.restart()
  }

  function runFileSearch(query) {
    var q = String(query || "").trim()
    if (!root.opened || q.length < 2 || q.charAt(0) === "=") {
      root.fileSearching = false
      return
    }
    if (activeTab !== "all" && activeTab !== "files") {
      root.fileSearching = false
      return
    }
    if (fileSearchProcess.running) return
    if (!root.homeDir) {
      root.fileSearching = false
      return
    }
    root.runningFileQuery = q
    root.lastFileQuery = q
    root.fileSearching = true
    // Safe argv execution: zero shell string interpolation
    fileSearchProcess.command = [
      "bash", "-c",
      'if command -v fd >/dev/null 2>&1; then exec fd --max-results "$1" --max-depth 5 --exclude .git --exclude node_modules --exclude .cache --absolute-path --color never -- "$2" "$3"; else find "$3" -maxdepth 4 -not -path "*/.git/*" -not -path "*/node_modules/*" -not -path "*/.cache/*" -iname "*$2*" 2>/dev/null | head -n "$1"; fi',
      "bash",
      String(root.maxFileItems),
      q,
      root.homeDir
    ]
    fileSearchProcess.running = true
  }

  function handleFileSearchOutput(rawText) {
    if (root.runningFileQuery !== root.pendingFileQuery) return
    root.fileSearching = false
    if (!root.opened || root.pendingFileQuery.length < 2 || root.pendingFileQuery.charAt(0) === "=") return
    var lines = String(rawText || "").split("\n")
    var parsed = []
    var limit = root.activeTab === "files" ? root.maxFileItems : 8
    for (var i = 0; i < lines.length && parsed.length < root.maxFileItems; i++) {
      var line = lines[i].trim()
      if (!line) continue
      var isDir = line.length > 1 && line.charAt(line.length - 1) === "/"
      var cleanPath = isDir ? line.slice(0, -1) : line
      var slash = cleanPath.lastIndexOf("/")
      var baseName = slash >= 0 ? cleanPath.slice(slash + 1) : cleanPath
      var parentDir = slash > 0 ? cleanPath.slice(0, slash) : "/"
      var displaySub = cleanPath
      if (root.homeDir && displaySub.indexOf(root.homeDir) === 0) {
        displaySub = "~" + displaySub.slice(root.homeDir.length)
      }
      parsed.push({
        kind: "file",
        isDir: isDir,
        glyph: isDir ? "\u{F024B}" : "\u{F0214}",
        title: baseName || cleanPath,
        subtitle: displaySub,
        categoryLabel: strings.t("section.files"),
        iconPath: "",
        desktopId: "",
        filePath: cleanPath,
        parentDir: parentDir,
        command: "",
        argv: [],
        copyText: cleanPath,
        previewText: displaySub,
        swatchHex: "",
        score: 300 - parsed.length,
        limitGroup: limit
      })
    }
    root.fileResults = parsed
    root.rebuildResults()
  }

  function ensureClipboardLoaded() {
    if (root.clipboardLoaded) return
    root.clipboardLoaded = true
    root.loadClipboardHistory()
  }

  function loadClipboardHistory() {
    if (clipProbeProcess.running) return
    // Probe cliphist first; fallback to Omarchy's local clipboard-history.json, then wl-paste.
    clipProbeProcess.command = [
      "bash", "-c",
      'if command -v cliphist >/dev/null 2>&1; then echo "__CLIPHIST__"; cliphist list 2>/dev/null | head -n 60; fi'
    ]
    clipProbeProcess.running = true
  }

  function handleClipProbeOutput(rawText) {
    var text = String(rawText || "")
    if (text.indexOf("__CLIPHIST__") === 0) {
      var lines = text.split("\n")
      var parsed = []
      for (var i = 1; i < lines.length && parsed.length < root.maxClipboardItems; i++) {
        var line = lines[i]
        if (!line) continue
        var tabIdx = line.indexOf("\t")
        var clipId = tabIdx >= 0 ? line.slice(0, tabIdx) : ""
        var preview = tabIdx >= 0 ? line.slice(tabIdx + 1) : line
        var clean = preview.replace(/\s+/g, " ").trim()
        if (!clean) continue
        parsed.push({
          kind: "clipboard",
          glyph: "\u{F014C}",
          title: clean.length > 90 ? clean.slice(0, 90) + "…" : clean,
          subtitle: strings.t("clipboard.subtitle"),
          categoryLabel: strings.t("section.clipboard"),
          iconPath: "",
          desktopId: "",
          filePath: "",
          parentDir: "",
          clipId: clipId,
          copyText: preview,
          previewText: preview.slice(0, 2000),
          charCount: preview.length,
          swatchHex: "",
          isImage: false,
          score: 500 - parsed.length
        })
      }
      if (parsed.length > 0) {
        root.clipboardSource = "cliphist"
        root.clipboardEntries = parsed
        root.rebuildResults()
        return
      }
    }
    // Fallback 1: Omarchy local clipboard-history.json via FileView
    omarchyClipFile.reload()
  }

  function handleOmarchyClipboardJson(rawText) {
    var parsed = []
    try {
      var arr = JSON.parse(String(rawText || "[]"))
      if (Array.isArray(arr)) {
        for (var i = 0; i < arr.length && parsed.length < root.maxClipboardItems; i++) {
          var entry = arr[i]
          if (!entry || typeof entry !== "object") continue
          if (entry.type === "text" && typeof entry.text === "string") {
            var full = entry.text
            var oneLine = full.replace(/\s+/g, " ").trim()
            if (!oneLine) continue
            parsed.push({
              kind: "clipboard",
              glyph: "\u{F014C}",
              title: oneLine.length > 90 ? oneLine.slice(0, 90) + "…" : oneLine,
              subtitle: strings.tn("clipboard.chars", full.length).arg(Commons.I18n.formatNumber(full.length)),
              categoryLabel: strings.t("section.clipboard"),
              iconPath: "",
              desktopId: "",
              filePath: "",
              parentDir: "",
              clipId: "",
              copyText: full,
              previewText: full.slice(0, 2000),
              charCount: full.length,
              swatchHex: "",
              isImage: false,
              score: 500 - parsed.length
            })
          } else if (entry.type === "image" && typeof entry.path === "string" && entry.path) {
            var p = entry.path
            var slash = p.lastIndexOf("/")
            var name = slash >= 0 ? p.slice(slash + 1) : p
            parsed.push({
              kind: "clipboard",
              glyph: "\u{F0214}",
              title: strings.t("clipboard.image") + " · " + name,
              subtitle: p,
              categoryLabel: strings.t("section.clipboard"),
              iconPath: "",
              desktopId: "",
              filePath: p,
              parentDir: slash > 0 ? p.slice(0, slash) : "/",
              clipId: "",
              copyText: p,
              previewText: p,
              charCount: 0,
              swatchHex: "",
              isImage: true,
              score: 500 - parsed.length
            })
          }
        }
      }
    } catch (err) {
      parsed = []
    }
    if (parsed.length > 0) {
      root.clipboardSource = "omarchy"
      root.clipboardEntries = parsed
      root.rebuildResults()
      return
    }
    // Fallback 2: current wl-paste value
    if (!wlPasteProcess.running) {
      wlPasteProcess.command = ["wl-paste", "--no-newline"]
      wlPasteProcess.running = true
    }
  }

  function handleWlPasteOutput(rawText) {
    var full = String(rawText || "")
    var oneLine = full.replace(/\s+/g, " ").trim()
    if (!oneLine) {
      root.clipboardEntries = []
      root.clipboardSource = "none"
      root.rebuildResults()
      return
    }
    root.clipboardSource = "wl-paste"
    root.clipboardEntries = [{
      kind: "clipboard",
      glyph: "\u{F014C}",
      title: oneLine.length > 90 ? oneLine.slice(0, 90) + "…" : oneLine,
      subtitle: strings.tn("clipboard.chars", full.length).arg(Commons.I18n.formatNumber(full.length)),
      categoryLabel: strings.t("section.clipboard"),
      iconPath: "",
      desktopId: "",
      filePath: "",
      parentDir: "",
      clipId: "",
      copyText: full,
      previewText: full.slice(0, 2000),
      charCount: full.length,
      swatchHex: "",
      isImage: false,
      score: 500
    }]
    root.rebuildResults()
  }

  function showCopiedNotice(label) {
    copiedNotice = label || strings.t("preview.copied")
    copiedTimer.restart()
  }

  function copyTextSafely(text) {
    var val = String(text || "")
    if (!val) return
    Util.execArgv(["wl-copy", "--", val])
  }

  function open(initialTabName) {
    if (typeof initialTabName === "string" && initialTabName.length > 0) {
      activeTab = normalizeTab(initialTabName)
    } else if (hostWidget && typeof hostWidget.initialTab === "string") {
      activeTab = normalizeTab(hostWidget.initialTab)
    } else {
      activeTab = "all"
    }
    queryText = ""
    selectedIndex = 0
    emojiSelectedIndex = 0
    copiedNotice = ""
    clipboardLoaded = false
    resetFileSearch()
    if (activeTab === "clipboard") ensureClipboardLoaded()
    rebuildResults()
    root.controller.show()
    Qt.callLater(focusSearchField)
  }

  function close() {
    resetFileSearch()
    copiedTimer.stop()
    copiedNotice = ""
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open("all")
  }

  function focusSearchField() {
    var content = panel.loadedContent
    if (content && content.searchField) {
      if (content.searchField.text !== root.queryText) {
        content.searchField.text = root.queryText
      }
      content.searchField.forceActiveFocus()
    }
  }

  function clearSearch() {
    queryText = ""
    selectedIndex = 0
    emojiSelectedIndex = 0
    resetFileSearch()
    var content = panel.loadedContent
    if (content && content.searchField) {
      content.searchField.text = ""
      content.searchField.forceActiveFocus()
    }
    rebuildResults()
  }

  onOpenedChanged: {
    if (hostWidget && "popupOpen" in hostWidget && hostWidget.popupOpen !== opened) {
      hostWidget.popupOpen = opened
    }
    if (opened) {
      if (activeTab === "clipboard") ensureClipboardLoaded()
      rebuildResults()
      Qt.callLater(focusSearchField)
    } else {
      resetFileSearch()
      copiedTimer.stop()
      copiedNotice = ""
    }
  }

  Timer {
    id: fileSearchTimer
    interval: 160
    repeat: false
    onTriggered: root.runFileSearch(root.pendingFileQuery)
  }

  Timer {
    id: copiedTimer
    interval: 1400
    repeat: false
    onTriggered: root.copiedNotice = ""
  }

  Process {
    id: fileSearchProcess
    running: false
    stdout: StdioCollector {
      onStreamFinished: root.handleFileSearchOutput(this.text)
    }
    onExited: {
      if (root.opened && (root.activeTab === "all" || root.activeTab === "files") &&
          root.pendingFileQuery.length >= 2 && root.pendingFileQuery.charAt(0) !== "=" &&
          root.pendingFileQuery !== root.lastFileQuery) {
        fileSearchTimer.restart()
      } else if (root.runningFileQuery === root.pendingFileQuery) {
        root.fileSearching = false
      }
    }
  }

  Process {
    id: clipProbeProcess
    running: false
    stdout: StdioCollector {
      onStreamFinished: root.handleClipProbeOutput(this.text)
    }
  }

  Process {
    id: wlPasteProcess
    running: false
    stdout: StdioCollector {
      onStreamFinished: root.handleWlPasteOutput(this.text)
    }
  }

  FileView {
    id: omarchyClipFile
    path: root.clipboardLoaded ? root.omarchyClipboardPath : ""
    printErrors: false
    onLoaded: root.handleOmarchyClipboardJson(text())
    onLoadFailed: root.handleOmarchyClipboardJson("[]")
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Static catalog of system actions (no untrusted string interpolation anywhere)
  function quickActionsCatalog() {
    var darkLightCmd = root.isDarkSurface
      ? "omarchy-theme-set 'Catppuccin Latte'"
      : "if [ -d \"$HOME/.config/omarchy/themes/macshell\" ]; then omarchy-theme-set Macshell; else omarchy-theme-set 'Tokyo Night'; fi"
    return [
      {
        glyph: "\u{F033E}",
        title: strings.t("action.lock.title"),
        subtitle: strings.t("action.lock.subtitle"),
        keywords: "lock screen session security sleep",
        argv: ["omarchy-system-lock"]
      },
      {
        glyph: "\u{F04B2}",
        title: strings.t("action.sleep.title"),
        subtitle: strings.t("action.sleep.subtitle"),
        keywords: "sleep suspend standby power",
        argv: ["systemctl", "suspend"]
      },
      {
        glyph: "\u{F0709}",
        title: strings.t("action.restart.title"),
        subtitle: strings.t("action.restart.subtitle"),
        keywords: "restart reboot power",
        argv: ["omarchy-system", "reboot"]
      },
      {
        glyph: "\u{F0425}",
        title: strings.t("action.shutdown.title"),
        subtitle: strings.t("action.shutdown.subtitle"),
        keywords: "shutdown shut down power off halt",
        argv: ["omarchy-system", "shutdown"]
      },
      {
        glyph: "\u{F0100}",
        title: strings.t("action.screenshot.title"),
        subtitle: strings.t("action.screenshot.subtitle"),
        keywords: "screenshot capture snip image screen",
        argv: ["omarchy-capture-screenshot", "smart", "save"]
      },
      {
        glyph: "\u{F044A}",
        title: strings.t("action.screenrecord.title"),
        subtitle: strings.t("action.screenrecord.subtitle"),
        keywords: "screen record recording video capture",
        argv: ["omarchy-capture-screenrecording"]
      },
      {
        glyph: "\u{F050E}",
        title: strings.t("action.darklight.title"),
        subtitle: strings.t("action.darklight.subtitle"),
        keywords: "dark light mode theme appearance toggle",
        argv: ["bash", "-c", darkLightCmd]
      },
      {
        glyph: "\u{F009B}",
        title: strings.t("action.dnd.title"),
        subtitle: strings.t("action.dnd.subtitle"),
        keywords: "dnd do not disturb focus silence notifications",
        argv: ["omarchy-toggle-notification-silencing"]
      },
      {
        glyph: "\u{F040A}",
        title: strings.t("action.animations.title"),
        subtitle: strings.t("action.animations.subtitle"),
        keywords: "animations blur shadows motion effects performance",
        argv: ["omarchy-toggle-animations"]
      },
      {
        glyph: "\u{F0599}",
        title: strings.t("action.nightlight.title"),
        subtitle: strings.t("action.nightlight.subtitle"),
        keywords: "night light shift warm display temperature",
        argv: ["omarchy-toggle-nightlight"]
      },
      {
        glyph: "\u{F05A9}",
        title: strings.t("action.wifi.title"),
        subtitle: strings.t("action.wifi.subtitle"),
        keywords: "wifi wireless network internet radio",
        argv: ["bash", "-c", "nmcli -t -f WIFI g | grep -q enabled && nmcli radio wifi off || nmcli radio wifi on"]
      },
      {
        glyph: "\u{F00AF}",
        title: strings.t("action.bluetooth.title"),
        subtitle: strings.t("action.bluetooth.subtitle"),
        keywords: "bluetooth bt radio pair device",
        argv: ["omarchy-bluetooth-power", "toggle"]
      },
      {
        glyph: "\u{F0493}",
        title: strings.t("action.settings.title"),
        subtitle: strings.t("action.settings.subtitle"),
        keywords: "settings preferences system config ajustes",
        argv: ["bash", "-lc", "if command -v wacos-settings >/dev/null 2>&1; then exec wacos-settings; else exec omarchy-menu; fi"]
      },
      {
        glyph: "\u{F0159}",
        title: strings.t("action.forcequit.title"),
        subtitle: strings.t("action.forcequit.subtitle"),
        keywords: "force quit kill close hang app process forcar",
        argv: ["bash", "-lc", "if command -v wacos-force-quit >/dev/null 2>&1; then exec wacos-force-quit; else exec omarchy-shell shell toggle macshell.wacos-overlays; fi"]
      },
      {
        glyph: "\u{F01B4}",
        title: strings.t("action.emptytrash.title"),
        subtitle: strings.t("action.emptytrash.subtitle"),
        keywords: "empty trash bin clear garbage",
        argv: ["bash", "-c", "if command -v trash-empty >/dev/null 2>&1; then exec trash-empty -f; else exec gio trash --empty; fi"]
      },
      {
        glyph: "\u{F0450}",
        title: strings.t("action.reloadshell.title"),
        subtitle: strings.t("action.reloadshell.subtitle"),
        keywords: "reload shell plugins restart refresh",
        argv: ["omarchy-shell", "shell", "reloadPlugins"]
      },
      {
        glyph: "\u{F03D8}",
        title: strings.t("action.theme.title"),
        subtitle: strings.t("action.theme.subtitle"),
        keywords: "theme picker colors appearance switcher",
        argv: ["omarchy-menu", "summon", "appearance.theme"]
      },
      {
        glyph: "\u{F018D}",
        title: strings.t("action.terminal.title"),
        subtitle: strings.t("action.terminal.subtitle"),
        keywords: "terminal shell console foot kitty ghostty",
        argv: ["omarchy-launch-terminal"]
      },
      {
        glyph: "\u{F024B}",
        title: strings.t("action.files.title"),
        subtitle: strings.t("action.files.subtitle"),
        keywords: "files finder folder folio nautilus",
        argv: ["omarchy-launch-files"]
      }
    ]
  }

  function matchScore(title, extra, foldedQ) {
    if (!foldedQ) return 100
    var s = Smart.smartScore(title, foldedQ)
    if (s > 0) return s
    var hay = Smart.fold(extra)
    if (hay.indexOf(foldedQ) >= 0) return 35
    var tokens = foldedQ.split(/\s+/).filter(function(t) { return t.length > 0 })
    if (tokens.length >= 2) {
      var full = Smart.fold(title + " " + extra)
      var allFound = true
      for (var i = 0; i < tokens.length; i++) {
        if (full.indexOf(tokens[i]) < 0) { allFound = false; break }
      }
      if (allFound) return 30
    }
    return 0
  }

  function rebuildResults() {
    var rawQ = String(queryText || "").trim()
    var fq = Smart.fold(rawQ)

    // Emoji tab has its own grid model
    if (activeTab === "emoji") {
      var filteredEmoji = EmojiData.filter(rawQ)
      root.emojiResults = filteredEmoji
      root.emojiSelectedIndex = filteredEmoji.length > 0
        ? Math.max(0, Math.min(root.emojiSelectedIndex, filteredEmoji.length - 1))
        : 0
      root.results = []
      root.selectedIndex = 0
      return
    }

    var out = []

    // Instant answer (calc / unit conversion / base / color / direct URL) in All mode
    if (activeTab === "all" && rawQ.length > 0) {
      var answer = Smart.instantAnswer(rawQ)
      if (answer) {
        var ansGlyph = "\u{F00EC}"
        var ansCat = strings.t("section.calc")
        var ansSub = strings.t("calc.subtitle")
        if (answer.kind === "convert") {
          ansCat = strings.t("section.convert")
        } else if (answer.kind === "base") {
          ansCat = strings.t("section.base")
        } else if (answer.kind === "color") {
          ansCat = strings.t("section.color")
          ansSub = answer.detail + " · " + strings.t("calc.subtitle")
        } else if (answer.kind === "url") {
          ansGlyph = "\u{F059F}"
          ansCat = strings.t("section.url")
          ansSub = strings.t("url.subtitle")
        }
        out.push({
          kind: answer.kind,
          glyph: ansGlyph,
          title: answer.display,
          subtitle: ansSub,
          categoryLabel: ansCat,
          iconPath: "",
          desktopId: "",
          filePath: "",
          parentDir: "",
          argv: [],
          copyText: answer.value,
          urlValue: answer.kind === "url" ? answer.value : "",
          previewText: answer.detail ? (answer.detail + " = " + answer.display) : answer.value,
          swatchHex: answer.swatchHex || "",
          score: 2000
        })
      }
    }

    // Apps
    var appHits = []
    if (activeTab === "all" || activeTab === "apps") {
      var entries = DesktopEntries.applications ? (DesktopEntries.applications.values || []) : []
      for (var j = 0; j < entries.length; j++) {
        var entry = entries[j]
        if (!entry || entry.noDisplay) continue
        var name = String(entry.name || entry.id || "")
        if (!name) continue
        var sub = String(entry.genericName || entry.comment || "")
        var appScore = matchScore(name, sub + " " + String(entry.id || ""), fq)
        if (appScore > 0) {
          appHits.push({
            kind: "app",
            glyph: "\u{F003B}",
            title: name,
            subtitle: sub || strings.t("section.apps"),
            categoryLabel: strings.t("section.apps"),
            iconPath: entry.icon ? Quickshell.iconPath(String(entry.icon), true) : "",
            desktopId: String(entry.id || ""),
            filePath: "",
            parentDir: "",
            argv: [],
            copyText: name,
            previewText: sub || name,
            swatchHex: "",
            score: appScore
          })
        }
      }
      appHits.sort(function(x, y) {
        if (y.score !== x.score) return y.score - x.score
        return x.title.localeCompare(y.title)
      })
    }

    // System Actions
    var actionHits = []
    if (activeTab === "all" || activeTab === "actions") {
      var actions = quickActionsCatalog()
      for (var i = 0; i < actions.length; i++) {
        var a = actions[i]
        var aScore = matchScore(a.title, a.subtitle + " " + a.keywords, fq)
        if (aScore > 0) {
          actionHits.push({
            kind: "action",
            glyph: a.glyph,
            title: a.title,
            subtitle: a.subtitle,
            categoryLabel: strings.t("section.actions"),
            iconPath: "",
            desktopId: "",
            filePath: "",
            parentDir: "",
            argv: a.argv,
            copyText: a.title,
            previewText: a.subtitle,
            swatchHex: "",
            score: aScore,
            order: i
          })
        }
      }
      actionHits.sort(function(x, y) {
        if (y.score !== x.score) return y.score - x.score
        return x.order - y.order
      })
    }

    // Clipboard
    var clipHits = []
    if (activeTab === "clipboard") {
      for (var c = 0; c < clipboardEntries.length; c++) {
        var ce = clipboardEntries[c]
        if (!fq || Smart.fold(ce.title + " " + ce.previewText).indexOf(fq) >= 0) {
          clipHits.push(ce)
        }
      }
    }

    // Assemble per active tab
    if (activeTab === "apps") {
      out = out.concat(appHits.slice(0, 30))
    } else if (activeTab === "actions") {
      out = out.concat(actionHits)
    } else if (activeTab === "files") {
      out = out.concat(fileResults.slice(0, maxFileItems))
    } else if (activeTab === "clipboard") {
      out = out.concat(clipHits)
    } else {
      // All mode
      if (!fq) {
        out = out.concat(appHits.slice(0, 6)).concat(actionHits.slice(0, 6))
      } else {
        var combined = actionHits.concat(appHits)
        combined.sort(function(x, y) { return y.score - x.score })
        out = out.concat(combined.slice(0, 8))
        if (rawQ.length >= 2 && rawQ.charAt(0) !== "=" && fileResults.length > 0) {
          out = out.concat(fileResults.slice(0, 6))
        }
      }
    }

    // Web search fallback in All mode when query is non-empty and not a pure '=' calc
    if (activeTab === "all" && rawQ.length > 0 && rawQ.charAt(0) !== "=") {
      out.push({
        kind: "web",
        glyph: "\u{F059F}",
        title: strings.t("web.title").arg(rawQ),
        subtitle: strings.t("web.subtitle"),
        categoryLabel: strings.t("section.web"),
        iconPath: "",
        desktopId: "",
        filePath: "",
        parentDir: "",
        argv: ["xdg-open", Smart.webSearchUrl(rawQ)],
        copyText: Smart.webSearchUrl(rawQ),
        previewText: Smart.webSearchUrl(rawQ),
        swatchHex: "",
        score: -100
      })
    }

    root.results = out
    root.selectedIndex = out.length > 0 ? Math.max(0, Math.min(root.selectedIndex, out.length - 1)) : 0
  }

  function moveSelection(delta) {
    if (activeTab === "emoji") {
      if (emojiResults.length === 0) return
      var nextEm = emojiSelectedIndex + delta
      if (nextEm < 0) nextEm = 0
      if (nextEm >= emojiResults.length) nextEm = emojiResults.length - 1
      emojiSelectedIndex = nextEm
      var content = panel.loadedContent
      if (content && content.emojiGrid) content.emojiGrid.positionViewAtIndex(nextEm, GridView.Contain)
      return
    }
    if (results.length === 0) return
    var next = (selectedIndex + delta) % results.length
    if (next < 0) next += results.length
    selectedIndex = next
    var view = panel.loadedContent ? panel.loadedContent.resultsList : null
    if (view) view.positionViewAtIndex(next, ListView.Contain)
  }

  function activateCurrent(secondaryAction) {
    if (activeTab === "emoji") {
      activateEmoji(emojiSelectedIndex)
      return
    }
    activateIndex(selectedIndex, secondaryAction)
  }

  function activateEmoji(idx) {
    if (idx < 0 || idx >= emojiResults.length) return
    var em = emojiResults[idx]
    if (!em) return
    copyTextSafely(em.emoji)
    showCopiedNotice(em.emoji + " · " + strings.t("preview.copied"))
    root.close()
  }

  function activateIndex(index, secondaryAction) {
    if (index < 0 || index >= results.length) return
    var item = results[index]
    if (!item) return

    if (item.kind === "calc" || item.kind === "convert" || item.kind === "base" || item.kind === "color") {
      copyTextSafely(item.copyText)
      showCopiedNotice(strings.t("preview.copied"))
      root.close()
      return
    }
    if (item.kind === "url" && item.urlValue) {
      if (secondaryAction) {
        copyTextSafely(item.urlValue)
        showCopiedNotice(strings.t("preview.copied"))
      } else {
        Util.execArgv(["xdg-open", item.urlValue])
      }
      root.close()
      return
    }
    if (item.kind === "web" && item.argv && item.argv.length > 0) {
      if (secondaryAction) copyTextSafely(item.copyText)
      else Util.execArgv(item.argv)
      root.close()
      return
    }
    if (item.kind === "clipboard") {
      if (item.isImage && item.filePath && !secondaryAction) {
        Util.execArgv(["xdg-open", item.filePath])
      } else if (item.clipId && root.clipboardSource === "cliphist") {
        Util.execArgv(["bash", "-c", 'cliphist decode "$1" | wl-copy', "bash", item.clipId])
      } else {
        copyTextSafely(item.copyText)
      }
      showCopiedNotice(strings.t("preview.copied"))
      root.close()
      return
    }
    if (item.kind === "file" && item.filePath) {
      if (secondaryAction) {
        // Reveal in folio (falling back cleanly to xdg-open parent directory)
        var targetDir = item.isDir ? item.filePath : item.parentDir
        Util.execArgv(["bash", "-lc", 'if command -v folio >/dev/null 2>&1; then exec folio "$1"; else exec xdg-open "$1"; fi', "bash", targetDir])
      } else {
        Util.execArgv(["xdg-open", item.filePath])
      }
      root.close()
      return
    }
    if (item.kind === "action" && item.argv && item.argv.length > 0) {
      Util.execArgv(item.argv)
      root.close()
      return
    }
    if (item.kind === "app" && item.desktopId) {
      var entry = DesktopEntries.byId(item.desktopId)
      if (entry && typeof entry.execute === "function") {
        entry.execute()
      } else {
        Util.execArgv(["gtk-launch", item.desktopId])
      }
      root.close()
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: root.panelText
    elide: Text.ElideRight
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: panel.loadedContent ? panel.loadedContent.searchField : null
    contentWidth: panel.fittedContentWidth(Style.space(700))
    contentHeight: panel.fittedContentHeight(Style.space(456))

    content: Item {
      id: container
      property alias searchField: searchField
      property alias resultsList: resultsList
      property alias emojiGrid: emojiGrid
      implicitHeight: Style.space(456)

      // Subtle liquid-glass top specular edge highlight
      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: root.specularTop
        z: 2
      }

      ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: Style.space(10)

        // ---- Search bar ----
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(10)

          PlainText {
            text: "\u{F0349}"
            font.pixelSize: Style.font.title
            color: root.panelAccent
          }

          TextField {
            id: searchField
            Layout.fillWidth: true
            foreground: root.panelText
            accent: root.panelAccent
            font.pixelSize: Style.font.subtitle
            verticalPadding: Style.space(6)
            placeholderText: strings.t("search.placeholder")
            onTextChanged: {
              if (root.queryText === text) return
              root.queryText = text
              root.selectedIndex = 0
              root.emojiSelectedIndex = 0
              root.scheduleFileSearch(text)
              root.rebuildResults()
            }
            Keys.onPressed: function(event) {
              var isCtrl = (event.modifiers & Qt.ControlModifier) !== 0
              if (event.key === Qt.Key_Escape) {
                if (root.queryText.length > 0) root.clearSearch()
                else root.close()
                event.accepted = true
              } else if (event.key === Qt.Key_Tab) {
                root.cycleTab(1)
                event.accepted = true
              } else if (event.key === Qt.Key_Backtab) {
                root.cycleTab(-1)
                event.accepted = true
              } else if (event.key === Qt.Key_Down) {
                root.moveSelection(root.activeTab === "emoji" ? root.emojiCols : 1)
                event.accepted = true
              } else if (event.key === Qt.Key_Up) {
                root.moveSelection(root.activeTab === "emoji" ? -root.emojiCols : -1)
                event.accepted = true
              } else if (root.activeTab === "emoji" && event.key === Qt.Key_Right && cursorPosition === text.length) {
                root.moveSelection(1)
                event.accepted = true
              } else if (root.activeTab === "emoji" && event.key === Qt.Key_Left && cursorPosition === 0) {
                root.moveSelection(-1)
                event.accepted = true
              } else if (event.key === Qt.Key_PageDown) {
                root.moveSelection(root.activeTab === "emoji" ? root.emojiCols * 3 : 6)
                event.accepted = true
              } else if (event.key === Qt.Key_PageUp) {
                root.moveSelection(root.activeTab === "emoji" ? -root.emojiCols * 3 : -6)
                event.accepted = true
              } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.activateCurrent(isCtrl)
                event.accepted = true
              }
            }
          }

          Rectangle {
            visible: root.queryText.length > 0
            Layout.preferredWidth: Style.space(24)
            Layout.preferredHeight: Style.space(24)
            radius: height / 2
            color: clearMouse.containsMouse ? Style.hoverFillFor(root.panelText, root.panelAccent) : root.subtleTint

            PlainText {
              anchors.centerIn: parent
              text: "\u{F0156}"
              font.pixelSize: Style.font.caption
              color: root.panelText
              opacity: 0.78
            }

            MouseArea {
              id: clearMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.clearSearch()
            }
          }

          PlainText {
            readonly property int activeCount: root.activeTab === "emoji" ? root.emojiResults.length : root.results.length
            text: strings.tn("results.count", activeCount).arg(Commons.I18n.formatNumber(activeCount))
            font.pixelSize: Style.font.caption
            opacity: 0.6
          }
        }

        // ---- Category filter pills (WacOS Tahoe Spotlight modes) ----
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)

          Repeater {
            model: root.tabSpecs

            Rectangle {
              id: tabPill
              required property var modelData
              readonly property bool isCurrent: root.activeTab === modelData.key
              Layout.preferredHeight: Style.space(28)
              implicitWidth: tabInner.implicitWidth + Style.space(18)
              radius: root.pillRadius
              color: isCurrent
                ? Util.alpha(root.panelAccent, root.isDarkSurface ? 0.24 : 0.18)
                : (tabMouse.containsMouse ? root.subtleTint : "transparent")
              border.width: 1
              border.color: isCurrent
                ? Util.alpha(root.panelAccent, 0.55)
                : root.glassHairline

              RowLayout {
                id: tabInner
                anchors.centerIn: parent
                spacing: Style.space(5)

                PlainText {
                  text: tabPill.modelData.glyph
                  font.pixelSize: Style.font.bodySmall
                  color: tabPill.isCurrent ? root.panelAccent : root.panelText
                  opacity: tabPill.isCurrent ? 1.0 : 0.72
                }

                PlainText {
                  text: strings.t(tabPill.modelData.labelKey)
                  font.pixelSize: Style.font.caption
                  font.bold: tabPill.isCurrent
                  color: tabPill.isCurrent ? root.panelText : root.panelText
                  opacity: tabPill.isCurrent ? 1.0 : 0.78
                }
              }

              MouseArea {
                id: tabMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setActiveTab(tabPill.modelData.key)
              }
            }
          }

          Item { Layout.fillWidth: true }
        }

        PanelSeparator {
          Layout.fillWidth: true
        }

        // ---- Main two-pane body: results/emoji left, preview card right ----
        RowLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: Style.space(12)

          // Left pane
          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: Style.space(420)

            // Standard results list (zero animation on keystroke updates)
            ListView {
              id: resultsList
              anchors.fill: parent
              clip: true
              visible: root.activeTab !== "emoji" && root.results.length > 0
              model: root.results
              currentIndex: root.selectedIndex
              spacing: Style.space(3)
              boundsBehavior: Flickable.StopAtBounds
              reuseItems: false

              delegate: BorderSurface {
                id: resultRow
                required property var modelData
                required property int index

                readonly property bool isSelected: index === root.selectedIndex
                readonly property bool isHot: isSelected || rowMouse.containsMouse

                width: resultsList.width
                height: Style.space(46)
                radius: root.rowRadius
                color: isSelected
                  ? Style.selectedFillFor(root.panelText, root.panelAccent)
                  : (rowMouse.containsMouse
                    ? Style.hoverFillFor(root.panelText, root.panelAccent)
                    : "transparent")
                borderSpec: isHot
                  ? Border.controlSpec(isSelected ? "selected" : "hover-cursor", root.panelText, root.panelAccent)
                  : Border.none()

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(10)

                  Item {
                    Layout.preferredWidth: Style.space(28)
                    Layout.preferredHeight: Style.space(28)

                    Rectangle {
                      anchors.fill: parent
                      radius: Style.space(6)
                      visible: resultRow.modelData.swatchHex !== ""
                      color: resultRow.modelData.swatchHex || "transparent"
                      border.width: 1
                      border.color: root.glassHairline
                    }

                    Image {
                      anchors.fill: parent
                      source: resultRow.modelData.iconPath || ""
                      visible: source !== "" && resultRow.modelData.swatchHex === ""
                      fillMode: Image.PreserveAspectFit
                      smooth: true
                      asynchronous: true
                    }

                    PlainText {
                      anchors.centerIn: parent
                      visible: !resultRow.modelData.iconPath && resultRow.modelData.swatchHex === ""
                      text: resultRow.modelData.glyph
                      font.pixelSize: Style.font.subtitle
                      color: resultRow.isSelected ? root.panelAccent : root.panelText
                    }
                  }

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(1)

                    PlainText {
                      Layout.fillWidth: true
                      text: resultRow.modelData.title
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }

                    PlainText {
                      Layout.fillWidth: true
                      text: resultRow.modelData.subtitle
                      font.pixelSize: Style.font.caption
                      opacity: 0.68
                      visible: text !== ""
                    }
                  }

                  Rectangle {
                    Layout.preferredHeight: Style.space(18)
                    implicitWidth: catTagText.implicitWidth + Style.space(10)
                    radius: Style.space(5)
                    color: resultRow.isSelected
                      ? Util.alpha(root.panelAccent, 0.22)
                      : root.subtleTint
                    visible: root.activeTab === "all" && resultRow.modelData.categoryLabel !== ""

                    PlainText {
                      id: catTagText
                      anchors.centerIn: parent
                      text: resultRow.modelData.categoryLabel
                      font.pixelSize: Math.max(9, Style.font.caption - 1)
                      opacity: resultRow.isSelected ? 0.95 : 0.65
                    }
                  }
                }

                MouseArea {
                  id: rowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectedIndex = resultRow.index
                  onClicked: root.activateIndex(resultRow.index, false)
                }
              }
            }

            // Emoji Grid (WacOS emoji.rs inspired)
            GridView {
              id: emojiGrid
              anchors.fill: parent
              clip: true
              visible: root.activeTab === "emoji" && root.emojiResults.length > 0
              model: root.emojiResults
              cellWidth: Math.floor(width / root.emojiCols)
              cellHeight: Style.space(42)
              boundsBehavior: Flickable.StopAtBounds

              delegate: Rectangle {
                id: emojiCell
                required property var modelData
                required property int index
                readonly property bool isSel: index === root.emojiSelectedIndex
                width: emojiGrid.cellWidth
                height: emojiGrid.cellHeight
                radius: root.rowRadius
                color: isSel
                  ? Style.selectedFillFor(root.panelText, root.panelAccent)
                  : (emojiMouse.containsMouse ? Style.hoverFillFor(root.panelText, root.panelAccent) : "transparent")
                border.width: isSel ? 1 : 0
                border.color: Util.alpha(root.panelAccent, 0.55)

                PlainText {
                  anchors.centerIn: parent
                  text: emojiCell.modelData.emoji
                  font.pixelSize: Style.space(22)
                  elide: Text.ElideNone
                }

                MouseArea {
                  id: emojiMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.emojiSelectedIndex = emojiCell.index
                  onClicked: root.activateEmoji(emojiCell.index)
                }
              }
            }

            // Empty states
            ColumnLayout {
              anchors.centerIn: parent
              width: parent.width - Style.space(24)
              spacing: Style.space(6)
              visible: (root.activeTab !== "emoji" && root.results.length === 0) ||
                       (root.activeTab === "emoji" && root.emojiResults.length === 0)

              PlainText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: {
                  if (root.activeTab === "files") {
                    if (root.queryText.trim().length < 2) return strings.t("empty.files.idle")
                    if (root.fileSearching) return strings.t("empty.files.searching")
                    return strings.t("empty.files.none")
                  }
                  if (root.activeTab === "clipboard") return strings.t("empty.clipboard")
                  if (root.activeTab === "emoji") return strings.t("empty.emoji")
                  return strings.t("empty.title").arg(root.queryText)
                }
                font.pixelSize: Style.font.body
                font.bold: true
                wrapMode: Text.Wrap
              }

              PlainText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.activeTab === "clipboard"
                  ? strings.t("empty.clipboard.hint")
                  : strings.t("empty.hint")
                font.pixelSize: Style.font.caption
                opacity: 0.65
                wrapMode: Text.Wrap
                visible: root.activeTab !== "files" && root.activeTab !== "emoji"
              }
            }
          }

          // Vertical glass hairline divider
          Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            color: root.glassHairline
          }

          // Right preview / metadata pane (Raycast / WacOS Tahoe style)
          Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: Style.space(216)
            radius: root.rowRadius
            color: root.subtleTint
            border.width: 1
            border.color: root.glassHairline

            ColumnLayout {
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(10)

              // Large preview visual
              Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Style.space(64)
                Layout.preferredHeight: Style.space(64)

                Rectangle {
                  anchors.fill: parent
                  radius: Style.space(14)
                  visible: root.currentSelection !== null && root.currentSelection.swatchHex !== ""
                  color: (root.currentSelection && root.currentSelection.swatchHex) ? root.currentSelection.swatchHex : "transparent"
                  border.width: 1
                  border.color: root.glassHairline
                }

                Image {
                  anchors.fill: parent
                  visible: root.currentSelection !== null &&
                           root.currentSelection.iconPath !== "" &&
                           root.currentSelection.swatchHex === ""
                  source: (root.currentSelection && root.currentSelection.iconPath) ? root.currentSelection.iconPath : ""
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  asynchronous: true
                }

                PlainText {
                  anchors.centerIn: parent
                  visible: root.currentSelection === null ||
                           (root.currentSelection.iconPath === "" && root.currentSelection.swatchHex === "")
                  text: root.currentSelection ? root.currentSelection.glyph : "\u{F0349}"
                  font.pixelSize: root.activeTab === "emoji" ? Style.space(42) : Style.space(34)
                  color: root.panelAccent
                  elide: Text.ElideNone
                }
              }

              PlainText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.currentSelection ? root.currentSelection.title : strings.t("preview.emptyTitle")
                font.pixelSize: root.currentSelection && root.currentSelection.kind === "calc" ? Style.font.title : Style.font.subtitle
                font.bold: true
                maximumLineCount: 2
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
              }

              Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: Style.space(20)
                implicitWidth: previewCat.implicitWidth + Style.space(12)
                radius: height / 2
                color: Util.alpha(root.panelAccent, 0.2)
                visible: root.currentSelection !== null

                PlainText {
                  id: previewCat
                  anchors.centerIn: parent
                  text: root.currentSelection ? root.currentSelection.categoryLabel : ""
                  font.pixelSize: Math.max(9, Style.font.caption - 1)
                  color: root.panelText
                }
              }

              PanelSeparator {
                Layout.fillWidth: true
              }

              // Scrollable metadata/preview body (always Text.PlainText)
              Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: previewBody.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                PlainText {
                  id: previewBody
                  width: parent.width
                  text: {
                    if (!root.currentSelection) return strings.t("preview.emptyHint")
                    var sel = root.currentSelection
                    if (sel.kind === "clipboard" && sel.previewText) return sel.previewText
                    if (sel.kind === "file" && sel.filePath) return sel.filePath
                    if (sel.previewText) return sel.previewText
                    return sel.subtitle
                  }
                  font.pixelSize: Style.font.caption
                  opacity: 0.78
                  wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                  elide: Text.ElideNone
                }
              }

              // Action buttons in preview pane
              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(4)
                visible: root.currentSelection !== null

                Rectangle {
                  Layout.fillWidth: true
                  Layout.preferredHeight: Style.space(28)
                  radius: Style.space(7)
                  color: primaryBtnMouse.containsMouse
                    ? Util.alpha(root.panelAccent, 0.36)
                    : Util.alpha(root.panelAccent, 0.24)
                  border.width: 1
                  border.color: Util.alpha(root.panelAccent, 0.5)

                  PlainText {
                    anchors.centerIn: parent
                    text: {
                      if (!root.currentSelection) return strings.t("preview.open")
                      var k = root.currentSelection.kind
                      if (k === "calc" || k === "convert" || k === "base" || k === "color" || k === "clipboard" || k === "emoji") return strings.t("preview.copy")
                      if (k === "app") return strings.t("preview.launch")
                      if (k === "action") return strings.t("preview.run")
                      if (k === "web") return strings.t("preview.searchWeb")
                      return strings.t("preview.open")
                    }
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }

                  MouseArea {
                    id: primaryBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activateCurrent(false)
                  }
                }

                Rectangle {
                  Layout.fillWidth: true
                  Layout.preferredHeight: Style.space(26)
                  radius: Style.space(7)
                  visible: root.currentSelection !== null &&
                           (root.currentSelection.kind === "file" || root.currentSelection.kind === "url")
                  color: secondaryBtnMouse.containsMouse ? root.subtleTint : "transparent"
                  border.width: 1
                  border.color: root.glassHairline

                  PlainText {
                    anchors.centerIn: parent
                    text: root.currentSelection && root.currentSelection.kind === "file"
                      ? strings.t("preview.reveal")
                      : strings.t("preview.copyValue")
                    font.pixelSize: Style.font.caption
                    opacity: 0.85
                  }

                  MouseArea {
                    id: secondaryBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activateCurrent(true)
                  }
                }
              }
            }
          }
        }

        // ---- Footer keyboard hint & transient copied badge ----
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          PlainText {
            visible: root.copiedNotice !== ""
            text: root.copiedNotice
            font.pixelSize: Style.font.caption
            color: root.panelAccent
            font.bold: true
          }

          Item { Layout.fillWidth: true }

          PlainText {
            text: root.activeTab === "emoji" ? strings.t("hint.emoji") : strings.t("hint.navigate")
            font.pixelSize: Style.font.caption
            opacity: 0.56
          }
        }
      }
    }
  }
}
