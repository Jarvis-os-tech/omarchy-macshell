.pragma library

var MAX_TEXT_PREVIEW_BYTES = 65536
var MAX_TITLE_CHARS = 240
var MAX_BODY_CHARS = 600
var MAX_NOTIFICATIONS = 100

var IMAGE_EXTS = {
  png: true, jpg: true, jpeg: true, webp: true, gif: true,
  svg: true, bmp: true, avif: true, ico: true, tif: true, tiff: true
}

var TEXT_EXTS = {
  txt: true, md: true, markdown: true, rst: true, log: true, csv: true,
  json: true, jsonc: true, toml: true, yaml: true, yml: true, ini: true,
  conf: true, cfg: true, xml: true, html: true, htm: true, css: true,
  scss: true, qml: true, js: true, mjs: true, ts: true, tsx: true,
  jsx: true, rs: true, py: true, sh: true, bash: true, zsh: true,
  lua: true, go: true, c: true, h: true, cc: true, cpp: true, hpp: true,
  java: true, kt: true, rb: true, sql: true, cmake: true, desktop: true,
  service: true, env: true, diff: true, patch: true
}

function truncateText(raw, maxLen) {
  var s = String(raw === undefined || raw === null ? "" : raw)
  var limit = maxLen > 0 ? maxLen : MAX_TITLE_CHARS
  if (s.length <= limit) return s
  return s.substring(0, Math.max(0, limit - 1)) + "\u2026"
}

function sanitizePath(raw) {
  var s = String(raw === undefined || raw === null ? "" : raw).trim()
  if (!s) return ""
  if (s.indexOf("\u0000") >= 0) return ""
  if (s.indexOf("\n") >= 0 || s.indexOf("\r") >= 0) return ""
  if (s.indexOf("file://") === 0) {
    try {
      s = decodeURIComponent(s.substring(7))
    } catch (e) {
      s = s.substring(7)
    }
  }
  return s
}

function baseName(path) {
  var clean = sanitizePath(path)
  if (!clean) return ""
  var parts = clean.replace(/\/+$/, "").split("/")
  return parts.length ? parts[parts.length - 1] : clean
}

function dirName(path) {
  var clean = sanitizePath(path).replace(/\/+$/, "")
  var idx = clean.lastIndexOf("/")
  if (idx <= 0) return "/"
  return clean.substring(0, idx)
}

function fileExt(path) {
  var name = baseName(path)
  var dot = name.lastIndexOf(".")
  if (dot <= 0 || dot === name.length - 1) return ""
  return name.substring(dot + 1).toLowerCase()
}

function previewKindForPath(path) {
  var ext = fileExt(path)
  if (IMAGE_EXTS[ext]) return "image"
  if (TEXT_EXTS[ext]) return "text"
  var name = baseName(path).toLowerCase()
  if (name === "readme" || name === "license" || name === "makefile" || name === "dockerfile" || name === "cmakelists.txt") {
    return "text"
  }
  return "meta"
}

function formatBytes(bytes) {
  var n = Number(bytes)
  if (!isFinite(n) || n < 0) return "0 B"
  if (n < 1024) return Math.round(n) + " B"
  var units = ["KB", "MB", "GB", "TB"]
  var v = n / 1024
  var u = 0
  while (v >= 1024 && u < units.length - 1) {
    v /= 1024
    u++
  }
  return (v >= 100 ? Math.round(v) : v.toFixed(1)) + " " + units[u]
}

function fileUrlFromPath(path) {
  var clean = sanitizePath(path)
  if (!clean || clean.charAt(0) !== "/") return ""
  var segs = clean.split("/")
  var encoded = []
  for (var i = 0; i < segs.length; i++) {
    encoded.push(encodeURIComponent(segs[i]))
  }
  return "file://" + encoded.join("/")
}

function parseJsonSafe(raw, fallback) {
  if (!raw || typeof raw !== "string") return fallback
  try {
    var parsed = JSON.parse(raw)
    return parsed === null || parsed === undefined ? fallback : parsed
  } catch (e) {
    return fallback
  }
}

function buildWorkspaceData(workspacesRaw, clientsRaw, activeWorkspaceId) {
  var wsList = Array.isArray(workspacesRaw) ? workspacesRaw : []
  var clList = Array.isArray(clientsRaw) ? clientsRaw : []
  var byWs = {}
  var orderedWs = []
  var seenIds = {}

  for (var i = 0; i < wsList.length; i++) {
    var w = wsList[i]
    if (!w || w.id === undefined || w.id === null) continue
    var id = Number(w.id)
    if (!isFinite(id)) continue
    seenIds[id] = true
    var entry = {
      id: id,
      name: truncateText(w.name !== undefined ? String(w.name) : String(id), 24),
      monitor: truncateText(w.monitor || "", 32),
      isSpecial: id < 0,
      active: id === Number(activeWorkspaceId),
      windows: []
    }
    byWs[id] = entry
    orderedWs.push(entry)
  }

  var allWindows = []
  for (var j = 0; j < clList.length; j++) {
    var c = clList[j]
    if (!c || !c.mapped || c.hidden) continue
    var wsId = (c.workspace && c.workspace.id !== undefined) ? Number(c.workspace.id) : 1
    if (!isFinite(wsId)) wsId = 1
    if (!byWs[wsId]) {
      byWs[wsId] = {
        id: wsId,
        name: truncateText((c.workspace && c.workspace.name) ? String(c.workspace.name) : String(wsId), 24),
        monitor: "",
        isSpecial: wsId < 0,
        active: wsId === Number(activeWorkspaceId),
        windows: []
      }
      orderedWs.push(byWs[wsId])
      seenIds[wsId] = true
    }
    var win = {
      address: String(c.address || ""),
      title: truncateText(c.title || c.initialTitle || c.class || "Window", 120),
      appClass: truncateText(c.class || c.initialClass || "", 48),
      workspaceId: wsId,
      workspaceName: byWs[wsId].name,
      focusHistoryID: Number(c.focusHistoryID !== undefined ? c.focusHistoryID : 999),
      floating: !!c.floating,
      atX: Array.isArray(c.at) ? Number(c.at[0] || 0) : 0,
      atY: Array.isArray(c.at) ? Number(c.at[1] || 0) : 0,
      sizeW: Array.isArray(c.size) ? Math.max(1, Number(c.size[0] || 320)) : 320,
      sizeH: Array.isArray(c.size) ? Math.max(1, Number(c.size[1] || 200)) : 200,
      pid: Number(c.pid || 0)
    }
    byWs[wsId].windows.push(win)
    allWindows.push(win)
  }

  orderedWs.sort(function(a, b) {
    if (a.isSpecial !== b.isSpecial) return a.isSpecial ? 1 : -1
    return a.id - b.id
  })

  for (var k = 0; k < orderedWs.length; k++) {
    orderedWs[k].windows.sort(function(a, b) {
      return a.focusHistoryID - b.focusHistoryID
    })
  }

  allWindows.sort(function(a, b) {
    return a.focusHistoryID - b.focusHistoryID
  })

  var nextId = 1
  while (seenIds[nextId]) nextId++

  return {
    workspaces: orderedWs,
    allWindows: allWindows,
    nextWorkspaceId: nextId
  }
}

function buildAppSwitcherList(clientsRaw) {
  var clList = Array.isArray(clientsRaw) ? clientsRaw : []
  var mapped = []
  for (var i = 0; i < clList.length; i++) {
    var c = clList[i]
    if (!c || !c.mapped || c.hidden) continue
    mapped.push(c)
  }
  mapped.sort(function(a, b) {
    var fa = Number(a.focusHistoryID !== undefined ? a.focusHistoryID : 999)
    var fb = Number(b.focusHistoryID !== undefined ? b.focusHistoryID : 999)
    return fa - fb
  })

  var groups = {}
  var order = []
  for (var j = 0; j < mapped.length; j++) {
    var win = mapped[j]
    var cls = String(win.class || win.initialClass || "window")
    var key = cls.toLowerCase()
    if (!groups[key]) {
      groups[key] = {
        appKey: key,
        appClass: truncateText(cls, 48),
        title: truncateText(win.title || cls, 120),
        address: String(win.address || ""),
        workspaceId: (win.workspace && win.workspace.id !== undefined) ? Number(win.workspace.id) : 1,
        windowCount: 0
      }
      order.push(groups[key])
    }
    groups[key].windowCount += 1
  }
  return order
}

function parseNotificationRows(liveRaw, historyRaw) {
  var out = []
  var seen = {}
  var sources = [
    parseJsonSafe(liveRaw, []),
    parseJsonSafe(historyRaw, [])
  ]
  for (var s = 0; s < sources.length; s++) {
    var list = sources[s]
    if (!Array.isArray(list)) continue
    for (var i = 0; i < list.length && out.length < MAX_NOTIFICATIONS; i++) {
      var r = list[i]
      if (!r || typeof r !== "object") continue
      var key = String(r.key || (s + ":" + i + ":" + (r.summary || "")))
      if (seen[key]) continue
      seen[key] = true
      var app = truncateText(r.app || r.source || "System", 48)
      out.push({
        key: key,
        app: app,
        summary: truncateText(r.summary || "", MAX_TITLE_CHARS),
        body: truncateText(r.body || r.bodyLine || "", MAX_BODY_CHARS),
        ts: Number(r.ts || 0) || 0,
        urgency: Number(r.urgency !== undefined ? r.urgency : 1) || 1,
        live: s === 0
      })
    }
  }
  out.sort(function(a, b) {
    return (b.ts || 0) - (a.ts || 0)
  })
  return out
}

function groupNotifications(rows) {
  var list = Array.isArray(rows) ? rows : []
  var map = {}
  var groups = []
  for (var i = 0; i < list.length; i++) {
    var r = list[i]
    if (!r) continue
    var app = truncateText(r.app || "System", 48)
    var key = app.toLowerCase()
    if (!map[key]) {
      map[key] = {
        groupKey: key,
        app: app,
        latestTs: Number(r.ts || 0) || 0,
        urgency: Number(r.urgency || 1),
        items: []
      }
      groups.push(map[key])
    }
    if ((Number(r.ts || 0) || 0) > map[key].latestTs) {
      map[key].latestTs = Number(r.ts || 0) || 0
    }
    if ((Number(r.urgency || 1)) > map[key].urgency) {
      map[key].urgency = Number(r.urgency || 1)
    }
    map[key].items.push(r)
  }
  groups.sort(function(a, b) {
    return b.latestTs - a.latestTs
  })
  return groups
}

function monthGrid(year, monthIndex) {
  var first = new Date(year, monthIndex, 1)
  var startDow = first.getDay()
  var daysInMonth = new Date(year, monthIndex + 1, 0).getDate()
  var cells = []
  for (var p = 0; p < startDow; p++) {
    cells.push({ day: 0, inMonth: false })
  }
  for (var d = 1; d <= daysInMonth; d++) {
    cells.push({ day: d, inMonth: true })
  }
  while (cells.length % 7 !== 0) {
    cells.push({ day: 0, inMonth: false })
  }
  return cells
}

function iconGlyphForClass(appClass) {
  var c = String(appClass || "").toLowerCase()
  if (c.indexOf("foot") >= 0 || c.indexOf("kitty") >= 0 || c.indexOf("alacritty") >= 0 || c.indexOf("ghostty") >= 0 || c.indexOf("wezterm") >= 0 || c.indexOf("term") >= 0) return "\u{F07B7}"
  if (c.indexOf("chrom") >= 0 || c.indexOf("firefox") >= 0 || c.indexOf("brave") >= 0 || c.indexOf("zen") >= 0 || c.indexOf("browser") >= 0) return "\u{F01E7}"
  if (c.indexOf("folio") >= 0 || c.indexOf("nautilus") >= 0 || c.indexOf("dolphin") >= 0 || c.indexOf("thunar") >= 0 || c.indexOf("files") >= 0) return "\u{F024B}"
  if (c.indexOf("code") >= 0 || c.indexOf("nvim") >= 0 || c.indexOf("cursor") >= 0 || c.indexOf("zed") >= 0 || c.indexOf("antigravity") >= 0) return "\u{F03EB}"
  if (c.indexOf("spotify") >= 0 || c.indexOf("music") >= 0 || c.indexOf("mpv") >= 0 || c.indexOf("vlc") >= 0) return "\u{F075A}"
  if (c.indexOf("discord") >= 0 || c.indexOf("slack") >= 0 || c.indexOf("signal") >= 0 || c.indexOf("telegram") >= 0) return "\u{F009A}"
  if (c.indexOf("settings") >= 0 || c.indexOf("ajustes") >= 0) return "\u{F0493}"
  if (c.indexOf("image") >= 0 || c.indexOf("photo") >= 0 || c.indexOf("gimp") >= 0 || c.indexOf("imv") >= 0) return "\u{F02E9}"
  return "\u{F08C6}"
}

function relativeTimeSpec(tsSec, nowSec) {
  var ts = Number(tsSec || 0)
  if (!isFinite(ts) || ts <= 0) return { key: "nc.justNow", value: 0 }
  var diff = Math.max(0, Math.floor((nowSec - ts)))
  if (diff < 60) return { key: "nc.justNow", value: 0 }
  if (diff < 3600) return { key: "nc.minutesAgo", value: Math.floor(diff / 60) }
  if (diff < 86400) return { key: "nc.hoursAgo", value: Math.floor(diff / 3600) }
  return { key: "nc.daysAgo", value: Math.floor(diff / 86400) }
}
