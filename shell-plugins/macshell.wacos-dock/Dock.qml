import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null
  property var barWidgetRegistry: null
  property var pluginRegistry: null

  property var dockConfig: ({})
  property var localConfig: ({})

  readonly property string homeDir: Quickshell.env("HOME")
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/wacos-dock"
  readonly property string localConfigPath: stateDir + "/config.json"
  readonly property string downloadsDir: homeDir + "/Downloads"
  readonly property string documentsDir: homeDir + "/Documents"
  readonly property string trashFilesDir: (Quickshell.env("XDG_DATA_HOME") || (homeDir + "/.local/share")) + "/Trash/files"
  readonly property string trashEmptySoundPath: (Quickshell.env("XDG_DATA_HOME") || (homeDir + "/.local/share")) + "/sounds/macshell/trash-empty.wav"

  // Resolved utility icon URLs (macOS Tahoe PNGs bundled inside this plugin)
  readonly property url finderIcon: Qt.resolvedUrl("icons/finder.png")
  readonly property url launchpadIcon: Qt.resolvedUrl("icons/launchpad.png")
  readonly property url downloadsIcon: Qt.resolvedUrl("icons/folder-downloads.png")
  readonly property url documentsIcon: Qt.resolvedUrl("icons/folder-docs.png")
  readonly property url trashEmptyIcon: Qt.resolvedUrl("icons/trash-empty.png")
  readonly property url trashFullIcon: Qt.resolvedUrl("icons/trash-full.png")

  signal appLaunched(string key)
  signal ipcOpenStack(string kind)
  signal ipcToggleStack(string kind)
  signal ipcClosePopups()

  FileView {
    id: shellConfigFile
    path: root.homeDir + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text())
        root.dockConfig = parsed && parsed.dock ? parsed.dock : ({})
      } catch (e) {
        root.dockConfig = ({})
      }
    }
    onLoadFailed: root.dockConfig = ({})
  }

  FileView {
    id: localConfigFile
    path: root.localConfigPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text())
        root.localConfig = Util.isPlainObject(parsed) ? parsed : ({})
      } catch (e) {
        root.localConfig = ({})
      }
    }
    onLoadFailed: root.localConfig = ({})
  }

  property string pendingConfigJson: ""

  Process {
    id: configWriterProc
    command: [
      "python3", "-c",
      "import os, sys, tempfile\n" +
      "path, payload = sys.argv[1], sys.argv[2]\n" +
      "d = os.path.dirname(path)\n" +
      "os.makedirs(d, exist_ok=True)\n" +
      "fd, tmp = tempfile.mkstemp(prefix='.cfg-', dir=d)\n" +
      "try:\n" +
      "    with os.fdopen(fd, 'w', encoding='utf-8') as f:\n" +
      "        f.write(payload + '\\n')\n" +
      "    os.replace(tmp, path)\n" +
      "except Exception:\n" +
      "    try: os.unlink(tmp)\n" +
      "    except OSError: pass\n" +
      "    raise\n",
      root.localConfigPath,
      root.pendingConfigJson
    ]
    onExited: {
      // Flush any subsequent mutation queued while writer ran
      if (root.queuedConfigJson.length > 0) {
        var next = root.queuedConfigJson
        root.queuedConfigJson = ""
        root.writeLocalConfigPayload(next)
      }
    }
  }

  property string queuedConfigJson: ""

  function writeLocalConfigPayload(payload) {
    if (configWriterProc.running) {
      root.queuedConfigJson = payload
      return
    }
    root.pendingConfigJson = payload
    configWriterProc.running = true
  }

  function saveLocalConfigPatch(patch) {
    var next = Object.assign({}, root.localConfig, patch)
    root.localConfig = next
    root.writeLocalConfigPayload(JSON.stringify(next, null, 2))
  }

  readonly property string position: DockModel.normalizePosition(
    root.localConfig.position !== undefined ? root.localConfig.position : dockConfig.position
  )
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string visibility: DockModel.normalizeVisibility(
    root.localConfig.visibility !== undefined ? root.localConfig.visibility : dockConfig.visibility,
    dockConfig.autohide
  )
  readonly property string backgroundMode: DockModel.normalizeBackground(
    root.localConfig.background !== undefined ? root.localConfig.background : dockConfig.background,
    dockConfig.backdrop
  )
  readonly property string stackViewMode: DockModel.normalizeStackMode(root.localConfig.stackViewMode)
  readonly property bool soundEffects: root.localConfig.soundEffects !== false

  function setStackViewMode(mode) {
    var normalized = DockModel.normalizeStackMode(mode)
    if (normalized === root.stackViewMode) return
    saveLocalConfigPatch({ stackViewMode: normalized })
  }

  function setSoundEffects(flag) {
    var next = !!flag
    if (next === root.soundEffects) return
    saveLocalConfigPatch({ soundEffects: next })
  }

  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values || []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values || []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries) || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  readonly property var rawPinnedKeys: DockModel.pinnedIds(root.dockConfig, root.localConfig)

  readonly property var pinnedKeys: {
    var appsRevision = DesktopEntries.applications.values.length
    return root.rawPinnedKeys.filter(function(id) {
      return !!DesktopEntries.byId(id)
    })
  }

  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var pinned = root.pinnedKeys
    var windows = []
    var toplevels = Hyprland.toplevels.values || []
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      var workspace = toplevels[i].workspace
      var minimized = !!workspace && DockModel.isMinimizedWorkspace(workspace.name)
      if (toplevel.parent && !minimized) continue
      var entry = root.entryForAppId(toplevel.appId)
      var ipc = toplevels[i].lastIpcObject
      var winPid = ipc && DockModel.isSafePid(ipc.pid) ? Number(ipc.pid) : 0
      var winTitle = (toplevel.title ? String(toplevel.title) : "") || (ipc && ipc.title ? String(ipc.title) : "")
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: minimized,
        address: toplevels[i].address,
        pid: winPid,
        title: winTitle,
        toplevel: toplevel
      })
    }
    return DockModel.buildItems(pinned, windows)
  }

  readonly property var itemsByKey: {
    var byKey = {}
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  property alias itemModel: itemModel
  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // Bounded launch state for icon bounce (no idle loops)
  property var launches: ({})

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var keys = Object.keys(root.launches)
    if (keys.length === 0) return
    var next = {}
    var changed = false
    var now = Date.now()
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i]
      var info = root.launches[k]
      var item = root.itemsByKey[k]
      var count = item ? item.windows.length : 0
      if (count > info.windows || now - info.at > 2600) changed = true
      else next[k] = info
    }
    if (changed) root.launches = next
  }

  Timer {
    id: launchSettleTimer
    interval: 2700
    repeat: false
    onTriggered: root.settleLaunches()
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function labelFor(item) {
    var entry = entryFor(item)
    if (entry && entry.name) return String(entry.name)
    if (item && item.windows && item.windows.length > 0 && item.windows[0].title)
      return String(item.windows[0].title)
    return item ? String(item.key) : ""
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function canLaunchNewWindow(item) {
    return !!entryFor(item)
  }

  function terminalCommand(entry) {
    if (!entry || !entry.runInTerminal) return []
    return (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
  }

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows ? item.windows.length : 0 }
    root.launches = next
    launchSettleTimer.restart()
    root.appLaunched(item.key)

    var cmd = terminalCommand(entry)
    if (cmd.length > 0) {
      Util.execArgv(["omarchy-launch-tui"].concat(cmd))
      return
    }
    if (typeof entry.execute === "function") {
      entry.execute()
      return
    }
    Util.execArgv(["gtk-launch", entry.id + ".desktop"])
  }

  function activate(item) {
    if (!item) return
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var index = DockModel.pickClickWindow(item.windows, workspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  Component.onDestruction: flushNoAnimUnsets()

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function bringForward(win) {
    if (!win) return
    var address = String(win.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    if (!/^0x[0-9a-f]+$/i.test(address)) {
      if (win.toplevel && typeof win.toplevel.activate === "function") win.toplevel.activate()
      return
    }
    var target = "window = \"address:" + address + "\""
    if (win.minimized) {
      var monitor = Hyprland.focusedMonitor
      var workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      Util.execArgv([Quickshell.env("HOME") + "/.local/bin/wacos-genie", "restore", address])
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  function quit(item) {
    if (!item || !item.windows) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].toplevel && typeof windows[i].toplevel.close === "function")
        windows[i].toplevel.close()
    }
  }

  function canForceQuit(item) {
    if (!item || !item.windows) return false
    for (var i = 0; i < item.windows.length; i++) {
      if (DockModel.isSafePid(item.windows[i].pid)) return true
    }
    return false
  }

  function forceQuit(item) {
    if (!item || !item.windows) return
    var seen = {}
    var killed = false
    for (var i = 0; i < item.windows.length; i++) {
      var pid = item.windows[i].pid
      if (DockModel.isSafePid(pid) && !seen[pid]) {
        seen[pid] = true
        Util.execArgv(["kill", "-9", String(pid)])
        killed = true
      }
    }
    if (!killed) quit(item)
  }

  function showInFolder(item) {
    var entry = entryFor(item)
    var id = entry ? String(entry.id) : (item ? String(item.key) : "")
    var workDir = entry && entry.workingDirectory ? String(entry.workingDirectory) : ""
    var cmd0 = entry && entry.command && entry.command.length > 0 ? String(entry.command[0]) : ""
    Quickshell.execDetached([
      "python3", "-c",
      "import os, shutil, subprocess, sys\n" +
      "app_id, workdir, cmd0 = sys.argv[1], sys.argv[2], sys.argv[3]\n" +
      "target = ''\n" +
      "if workdir and os.path.isdir(workdir):\n" +
      "    target = workdir\n" +
      "if not target and app_id:\n" +
      "    xdg_home = os.environ.get('XDG_DATA_HOME', os.path.expanduser('~/.local/share'))\n" +
      "    xdg_dirs = os.environ.get('XDG_DATA_DIRS', '/usr/local/share:/usr/share').split(':')\n" +
      "    for d in [xdg_home] + xdg_dirs:\n" +
      "        p = os.path.join(d, 'applications', app_id + '.desktop')\n" +
      "        if os.path.isfile(p):\n" +
      "            target = os.path.dirname(p)\n" +
      "            break\n" +
      "if not target and cmd0:\n" +
      "    resolved = cmd0 if os.path.isabs(cmd0) else shutil.which(cmd0)\n" +
      "    if resolved and os.path.exists(resolved):\n" +
      "        target = os.path.dirname(os.path.realpath(resolved))\n" +
      "if not target:\n" +
      "    target = os.path.expanduser('~')\n" +
      "fm = shutil.which('arke') or shutil.which('folio') or shutil.which('xdg-open')\n" +
      "if fm:\n" +
      "    subprocess.Popen([fm, target], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)\n",
      id, workDir, cmd0
    ])
  }

  function isPinned(key) {
    return root.rawPinnedKeys.indexOf(DockModel.normalizeId(key)) >= 0
  }

  function setPinned(key, pinned) {
    var id = DockModel.normalizeId(key)
    if (!id) return
    var current = root.rawPinnedKeys.slice()
    var idx = current.indexOf(id)
    if (pinned) {
      if (idx < 0) current.push(id)
    } else {
      if (idx >= 0) current.splice(idx, 1)
    }
    saveLocalConfigPatch({ pinned: current })
  }

  function openLaunchpad() {
    Quickshell.execDetached([
      "env", "-u", "MALLOC_CONF", "bash", "-lc",
      "if omarchy-shell macshell.wacos-launchpad toggle >/dev/null 2>&1; then exit 0; fi; exec omarchy-menu apps"
    ])
  }

  function openAppsMenu() {
    Util.execArgv(["omarchy-menu", "apps"])
  }

  function openFolder(folderPath) {
    var target = folderPath ? String(folderPath) : root.homeDir
    Quickshell.execDetached([
      "env", "-u", "MALLOC_CONF", "bash", "-lc",
      'if command -v arke >/dev/null 2>&1; then exec arke "$1"; fi; if [[ -x "$HOME/.local/bin/arke" ]]; then exec "$HOME/.local/bin/arke" "$1"; fi; if command -v folio >/dev/null 2>&1; then exec folio "$1"; fi; exec xdg-open "$1"',
      "bash", target
    ])
  }

  function openFinder() {
    var arkeItem = root.itemFor("io.github.koimsurai.Arke")
    if (arkeItem && arkeItem.running) {
      root.activate(arkeItem)
      return
    }
    openFolder(root.homeDir)
  }

  // On-demand Stack loader (Downloads & Documents) — zero idle polling
  property string activeStackKind: "downloads"
  property var stackEntries: ({ downloads: [], documents: [] })
  property var stackTotals: ({ downloads: 0, documents: 0 })
  property bool stackLoading: false
  property bool stackError: false
  property string stackRequestKind: ""

  function dirForStack(kind) {
    return kind === "documents" ? root.documentsDir : root.downloadsDir
  }

  Process {
    id: stackProc
    property string targetKind: "downloads"
    command: [
      "python3", "-c",
      "import json, os, sys\n" +
      "d = os.path.expanduser(sys.argv[1])\n" +
      "if not os.path.isdir(d):\n" +
      "    print(json.dumps({'total': 0, 'items': []}))\n" +
      "    sys.exit(0)\n" +
      "entries = []\n" +
      "with os.scandir(d) as it:\n" +
      "    for e in it:\n" +
      "        if e.name.startswith('.'): continue\n" +
      "        if e.name.endswith(('.crdownload', '.part', '.partial', '.tmp')): continue\n" +
      "        try:\n" +
      "            st = e.stat()\n" +
      "            is_dir = e.is_dir()\n" +
      "        except OSError:\n" +
      "            continue\n" +
      "        entries.append((st.st_mtime, e.name, e.path, is_dir, 0 if is_dir else st.st_size))\n" +
      "entries.sort(key=lambda x: x[0], reverse=True)\n" +
      "out = [{'name': n, 'path': p, 'isDir': isd, 'size': sz, 'mtime': int(mt)} for mt, n, p, isd, sz in entries[:12]]\n" +
      "print(json.dumps({'total': len(entries), 'items': out}))\n",
      root.dirForStack(root.stackRequestKind || "downloads")
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var kind = stackProc.targetKind
        try {
          var parsed = JSON.parse(text)
          var itemsList = parsed && Array.isArray(parsed.items) ? parsed.items : []
          var total = parsed && typeof parsed.total === "number" ? parsed.total : itemsList.length
          var nextEntries = Object.assign({}, root.stackEntries)
          nextEntries[kind] = itemsList
          root.stackEntries = nextEntries
          var nextTotals = Object.assign({}, root.stackTotals)
          nextTotals[kind] = total
          root.stackTotals = nextTotals
          root.stackError = false
        } catch (e) {
          root.stackError = true
        }
        root.stackLoading = false
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0 && root.stackLoading) {
        root.stackError = true
        root.stackLoading = false
      }
    }
  }

  function loadStack(kind) {
    var k = kind === "documents" ? "documents" : "downloads"
    root.activeStackKind = k
    root.stackRequestKind = k
    stackProc.targetKind = k
    root.stackError = false
    root.stackLoading = true
    stackProc.running = false
    stackProc.running = true
  }

  function openStackFile(filePath) {
    if (!filePath) return
    Util.execArgv(["xdg-open", String(filePath)])
  }

  // On-demand Trash state checker (no polling timer)
  property int trashCount: 0
  readonly property bool trashFull: trashCount > 0
  property bool trashBusy: false

  Process {
    id: trashCheckProc
    command: [
      "python3", "-c",
      "import os, sys\n" +
      "d = sys.argv[1]\n" +
      "if not os.path.isdir(d):\n" +
      "    print('0')\n" +
      "    sys.exit(0)\n" +
      "n = 0\n" +
      "with os.scandir(d) as it:\n" +
      "    for e in it:\n" +
      "        n += 1\n" +
      "print(str(n))\n",
      root.trashFilesDir
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var n = parseInt(String(text || "").trim(), 10)
        root.trashCount = isFinite(n) && n >= 0 ? n : 0
      }
    }
  }

  function refreshTrash() {
    trashCheckProc.running = false
    trashCheckProc.running = true
  }

  Process {
    id: trashSoundCheckProc
    command: [
      "bash", "-c",
      '[[ -f "$1" ]] && command -v pw-play >/dev/null 2>&1',
      "bash",
      root.trashEmptySoundPath
    ]
    onExited: function(exitCode) {
      if (exitCode === 0 && root.soundEffects) {
        Quickshell.execDetached(["pw-play", root.trashEmptySoundPath])
      }
    }
  }

  function playTrashEmptySound() {
    if (!root.soundEffects) return
    trashSoundCheckProc.running = false
    trashSoundCheckProc.running = true
  }

  Process {
    id: emptyTrashProc
    command: ["gio", "trash", "--empty"]
    onExited: function(exitCode) {
      root.trashBusy = false
      root.refreshTrash()
      if (exitCode === 0) root.playTrashEmptySound()
    }
  }

  function openTrash() {
    Util.execArgv(["gio", "open", "trash:///"])
  }

  function emptyTrash() {
    if (root.trashBusy) return
    root.trashBusy = true
    emptyTrashProc.running = false
    emptyTrashProc.running = true
  }

  readonly property string genieDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/wacos-genie"
  property string pendingMinimizeAddress: ""
  property string pendingSnapPath: ""
  property var genieSnapshots: ({})

  function normalizeHexAddr(addr) {
    var clean = String(addr || "").trim().toLowerCase().replace(/^0x/i, "")
    return /^[0-9a-f]+$/i.test(clean) ? ("0x" + clean) : ""
  }

  function cachedSnapshotUrl(addr) {
    var norm = normalizeHexAddr(addr)
    if (!norm) return ""
    var p = root.genieSnapshots[norm]
    return p ? ("file://" + p) : ""
  }

  Process {
    id: grimCaptureProc
    onExited: function(exitCode) {
      var addr = root.pendingMinimizeAddress
      var snapPath = root.pendingSnapPath
      root.pendingMinimizeAddress = ""
      root.pendingSnapPath = ""
      var snapUrl = ""
      if (exitCode === 0 && snapPath) {
        if (addr) {
          var next = ({})
          for (var k in root.genieSnapshots) next[k] = root.genieSnapshots[k]
          next[addr] = snapPath
          root.genieSnapshots = next
        }
        snapUrl = "file://" + snapPath
      }
      root.playGenieForAddress(addr, "minimize", snapUrl)
      if (addr) Util.execArgv(["omarchy-hyprland-window-minimize", addr])
      else Util.execArgv(["omarchy-hyprland-window-minimize"])
    }
  }

  function findToplevelByAddress(addr) {
    var norm = normalizeHexAddr(addr)
    var list = Hyprland.toplevels.values || []
    for (var i = 0; i < list.length; i++) {
      var tl = list[i]
      if (!tl) continue
      if (!norm) {
        if (tl.activated) return tl
        continue
      }
      if (normalizeHexAddr(tl.address) === norm) return tl
    }
    return null
  }

  signal genieRequest(string animMode, real sx, real sy, real sw, real sh, real dx, real dy, string iconUrl, string snapUrl)

  function playGenieForAddress(addr, animMode, snapUrl) {
    var mon = Hyprland.focusedMonitor
    var monW = mon && mon.width > 0 ? mon.width : 1280
    var monH = mon && mon.height > 0 ? mon.height : 720
    var monX = mon ? (mon.x || 0) : 0
    var monY = mon ? (mon.y || 0) : 0

    var sx = 80, sy = 80, sw = Math.max(400, monW - 160), sh = Math.max(240, monH - 160)
    var iconUrl = ""
    var dstX = monW / 2
    var dstY = root.position === "top" ? 36 : (monH - 36)

    var tl = findToplevelByAddress(addr)
    if (tl) {
      var ipc = tl.lastIpcObject
      if (ipc && Array.isArray(ipc.at) && Array.isArray(ipc.size)) {
        sx = Number(ipc.at[0]) - monX
        sy = Number(ipc.at[1]) - monY
        sw = Number(ipc.size[0])
        sh = Number(ipc.size[1])
      }
      var appId = tl.wayland && tl.wayland.appId ? String(tl.wayland.appId) : ""
      var entry = appId ? root.entryForAppId(appId) : null
      var key = entry ? DockModel.standInKey(entry.id, entry.categories, root.pinnedKeys) : appId
      var item = root.itemFor(key)
      if (item) {
        iconUrl = root.iconFor(item)
        var idx = -1
        for (var j = 0; j < root.items.length; j++) {
          if (root.items[j].key === key) { idx = j; break }
        }
        if (idx >= 0 && root.items.length > 0 && !root.vertical) {
          var estSlot = 54
          var totalW = (root.items.length + 5) * estSlot
          var startX = (monW - totalW) / 2 + 2.5 * estSlot
          dstX = Math.max(40, Math.min(monW - 40, startX + idx * estSlot))
        }
      }
    }
    root.genieRequest(animMode, sx, sy, sw, sh, dstX, dstY, iconUrl, snapUrl || "")
  }

  function minimizeWithGenie(addr) {
    if (grimCaptureProc.running) return
    var norm = normalizeHexAddr(addr)
    var tl = findToplevelByAddress(norm)
    if (!tl) {
      if (norm) Util.execArgv(["omarchy-hyprland-window-minimize", norm])
      else Util.execArgv(["omarchy-hyprland-window-minimize"])
      return
    }
    var resolvedAddr = normalizeHexAddr(tl.address) || norm
    var ipc = tl.lastIpcObject
    if (!ipc || !Array.isArray(ipc.at) || !Array.isArray(ipc.size) || ipc.size[0] < 20 || ipc.size[1] < 20) {
      root.playGenieForAddress(resolvedAddr, "minimize", "")
      if (resolvedAddr) Util.execArgv(["omarchy-hyprland-window-minimize", resolvedAddr])
      else Util.execArgv(["omarchy-hyprland-window-minimize"])
      return
    }
    var gx = Math.round(Number(ipc.at[0]))
    var gy = Math.round(Number(ipc.at[1]))
    var gw = Math.round(Number(ipc.size[0]))
    var gh = Math.round(Number(ipc.size[1]))
    var snapPath = root.genieDir + "/" + resolvedAddr.replace(/^0x/, "") + ".png"
    root.pendingMinimizeAddress = resolvedAddr
    root.pendingSnapPath = snapPath
    var geom = gx + "," + gy + " " + gw + "x" + gh
    grimCaptureProc.command = ["sh", "-c", "mkdir -p \"$1\" && exec grim -t png -l 0 -g \"$2\" \"$3\"", "sh", root.genieDir, geom, snapPath]
    grimCaptureProc.running = true
  }

  IpcHandler {
    target: "macshell.wacos-dock"
    function openStack(kind: string): void { root.ipcOpenStack(kind === "documents" ? "documents" : "downloads") }
    function toggleStack(kind: string): void { root.ipcToggleStack(kind === "documents" ? "documents" : "downloads") }
    function closePopups(): void { root.ipcClosePopups() }
    function setStackViewMode(mode: string): void { root.setStackViewMode(mode) }
    function setSoundEffects(flag: string): void { root.setSoundEffects(String(flag).toLowerCase() !== "false" && String(flag) !== "0") }
    function refreshTrash(): void { root.refreshTrash() }
    function pin(id: string): void { root.setPinned(id, true) }
    function unpin(id: string): void { root.setPinned(id, false) }
    function minimizeActive(): void { root.minimizeWithGenie("") }
    function minimizeWindow(address: string): void { root.minimizeWithGenie(address) }
    function testGenie(animMode: string): void { root.playGenieForAddress("", animMode === "restore" ? "restore" : "minimize", root.cachedSnapshotUrl("")) }
  }

  Component.onCompleted: {
    syncItemModel()
    refreshTrash()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      } else if (name === "minimized") {
        var parts = String(event.data || "").split(",")
        var rawAddr = (parts[0] || "").trim().replace(/^0x/i, "")
        var flag = (parts[1] || "").trim()
        if (flag === "1" && /^[0-9a-f]+$/i.test(rawAddr)) {
          root.minimizeWithGenie("0x" + rawAddr)
        }
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      Item {
        required property var modelData

        DockWindow {
          screen: modelData
          dock: root
        }

        GenieOverlay {
          id: genieOverlay
          screen: modelData
          dock: root

          Connections {
            target: root
            function onGenieRequest(animMode, sx, sy, sw, sh, dx, dy, iconUrl, snapUrl) {
              var mon = Hyprland.focusedMonitor
              if (!mon || !modelData || mon.name === modelData.name || Quickshell.screens.length === 1) {
                genieOverlay.play(animMode, sx, sy, sw, sh, dx, dy, iconUrl, snapUrl)
              }
            }
          }
        }
      }
    }
  }
}
