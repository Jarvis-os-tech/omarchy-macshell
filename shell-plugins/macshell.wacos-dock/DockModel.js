// Pure JS state and geometry helpers for WacOS Liquid Glass Dock.

var POSITIONS = ["top", "bottom", "left", "right"]
var VISIBILITIES = ["always", "first-app", "hidden", "off"]
var BACKGROUNDS = ["auto", "glassy", "none"]
var STACK_MODES = ["grid", "fan"]
var MINIMIZED_WORKSPACE = "special:minimized"

var STAND_INS = [
  { id: "omarchy-terminal", category: "TerminalEmulator" },
  { id: "omarchy-browser", category: "WebBrowser" }
]

function normalizePosition(value) {
  var position = String(value || "").trim().toLowerCase()
  return POSITIONS.indexOf(position) >= 0 ? position : "bottom"
}

function isVertical(position) {
  var normalized = normalizePosition(position)
  return normalized === "left" || normalized === "right"
}

function normalizeVisibility(value, autohide) {
  var visibility = String(value || "").trim().toLowerCase()
  if (VISIBILITIES.indexOf(visibility) >= 0) return visibility
  return autohide === true ? "hidden" : "first-app"
}

function normalizeBackground(value, legacyBackdrop) {
  var bg = String(value || "").trim().toLowerCase()
  if (BACKGROUNDS.indexOf(bg) >= 0) return bg
  if (legacyBackdrop === false) return "none"
  if (legacyBackdrop === true) return "glassy"
  return "auto"
}

function normalizeStackMode(value) {
  var mode = String(value || "").trim().toLowerCase()
  return STACK_MODES.indexOf(mode) >= 0 ? mode : "grid"
}

function normalizeId(value) {
  var id = String(value || "").trim()
  if (id.slice(-8) === ".desktop") id = id.slice(0, -8)
  return id
}

function pinnedIds(dockConfig, localConfig) {
  var source = null
  if (localConfig && Array.isArray(localConfig.pinned)) {
    source = localConfig.pinned
  } else if (dockConfig && Array.isArray(dockConfig.pinned)) {
    source = dockConfig.pinned
  } else {
    source = []
  }
  var ids = []
  for (var i = 0; i < source.length; i++) {
    var id = normalizeId(source[i])
    if (id && ids.indexOf(id) === -1) ids.push(id)
  }
  return ids
}

function isMinimizedWorkspace(name) {
  return String(name || "") === MINIMIZED_WORKSPACE
}

function claimingEntryId(appId, entries) {
  var id = String(appId || "")
  if (!id) return ""
  var list = entries || []
  var flag = "--app-id=" + id
  for (var i = 0; i < list.length; i++) {
    var words = String(list[i].execString || "").split(/\s+/)
    if (words.indexOf(flag) >= 0) return list[i].id
  }
  if (id.indexOf("org.omarchy.") !== 0) return ""
  var command = id.slice("org.omarchy.".length)
  for (var j = 0; j < list.length; j++) {
    var program = String((list[j].command || [])[0] || "")
    if (list[j].runInTerminal && program.slice(program.lastIndexOf("/") + 1) === command)
      return list[j].id
  }
  return ""
}

function webAppEntryId(appId, entries) {
  var id = String(appId || "")
  var end = id.indexOf("__")
  if (id.indexOf("chrome-") !== 0 || end <= "chrome-".length) return ""
  var host = id.slice(0, end + 2)
  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    if (String(list[i].startupClass || "").indexOf(host) === 0) return list[i].id
  }
  return ""
}

function iconCandidates(entryIcon, key) {
  var icon = String(entryIcon || "").trim()
  if (icon) return [icon]
  var id = String(key || "").trim()
  if (!id) return []
  var names = [id]
  if (id.indexOf("org.omarchy.") === 0) {
    var suffix = id.slice("org.omarchy.".length)
    if (suffix && suffix !== "omarchy") names.push(suffix)
    names.push("omarchy")
  } else if (id.toLowerCase() === "omarchy" && id !== "omarchy") {
    names.push("omarchy")
  }
  return names
}

function standInKey(key, categories, pinned) {
  var pins = pinned || []
  if (pins.indexOf(key) >= 0) return key
  for (var i = 0; i < STAND_INS.length; i++) {
    var standIn = STAND_INS[i]
    if (key !== standIn.id && pins.indexOf(standIn.id) >= 0 && (categories || []).indexOf(standIn.category) >= 0)
      return standIn.id
  }
  return key
}

function isDockWindow(win) {
  if (!win || !win.key) return false
  if (win.minimized === true) return true
  return win.hasEntry === true && win.workspaceId >= 1
}

function buildItems(pinned, windows) {
  var items = []
  var byKey = {}

  for (var i = 0; i < pinned.length; i++) {
    var pKey = pinned[i]
    if (!pKey || byKey[pKey]) continue
    var pItem = {
      key: pKey,
      pinned: true,
      windows: [],
      running: false,
      active: false
    }
    byKey[pKey] = pItem
    items.push(pItem)
  }

  for (var j = 0; j < windows.length; j++) {
    var win = windows[j]
    if (!isDockWindow(win)) continue
    var item = byKey[win.key]
    if (!item) {
      item = {
        key: win.key,
        pinned: false,
        windows: [],
        running: false,
        active: false
      }
      byKey[win.key] = item
      items.push(item)
    }
    item.windows.push(win)
    item.running = true
    if (win.toplevel && win.toplevel.activated) item.active = true
  }

  return items
}

function pickClickWindow(windows, activeWorkspaceId) {
  if (!windows || windows.length === 0) return -1
  for (var i = 0; i < windows.length; i++) {
    if (windows[i].workspaceId === activeWorkspaceId && !windows[i].minimized) return i
  }
  for (var j = 0; j < windows.length; j++) {
    if (!windows[j].minimized) return j
  }
  return 0
}

// Symmetric parabolic/smoothstep magnification falloff (from WacOS dock.rs):
// 1.0 at pointer center, 0.0 when |distance| >= reachPx.
function magnificationWeight(distancePx, reachPx) {
  if (!(reachPx > 0)) return 0
  var d = Math.abs(distancePx) / reachPx
  if (d >= 1.0) return 0
  var inv = 1.0 - d
  return inv * inv * (3.0 - 2.0 * inv)
}

// Quadratic fan arc offset (from WacOS pilhas.rs fan_pos).
function fanOffsetX(index, curve) {
  var fi = Math.max(0, Number(index) || 0)
  return Math.round((curve || 1.35) * fi * fi)
}

function fileExtension(name) {
  var s = String(name || "")
  var dot = s.lastIndexOf(".")
  if (dot <= 0 || dot === s.length - 1) return ""
  return s.slice(dot + 1).toLowerCase()
}

function fileCategory(name, isDir) {
  if (isDir) return "folder"
  var ext = fileExtension(name)
  if (["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp", "ico", "heic", "avif"].indexOf(ext) >= 0) return "image"
  if (ext === "pdf") return "pdf"
  if (["mp4", "mkv", "mov", "webm", "avi", "m4v"].indexOf(ext) >= 0) return "video"
  if (["mp3", "wav", "flac", "ogg", "m4a", "opus", "aac"].indexOf(ext) >= 0) return "audio"
  if (["zip", "tar", "gz", "xz", "bz2", "zst", "7z", "rar"].indexOf(ext) >= 0) return "archive"
  if (["js", "ts", "jsx", "tsx", "qml", "py", "rs", "go", "c", "cpp", "h", "sh", "lua", "json", "toml", "yaml", "yml", "html", "css", "sql"].indexOf(ext) >= 0) return "code"
  if (["md", "txt", "doc", "docx", "odt", "rtf", "csv", "xlsx", "pptx"].indexOf(ext) >= 0) return "doc"
  return "file"
}

function fileGlyph(name, isDir) {
  var cat = fileCategory(name, isDir)
  if (cat === "folder") return "\u{F024B}"
  if (cat === "image") return "\u{F021F}"
  if (cat === "pdf") return "\u{F0226}"
  if (cat === "video") return "\u{F022B}"
  if (cat === "audio") return "\u{F0223}"
  if (cat === "archive") return "\u{F05C4}"
  if (cat === "code") return "\u{F0174}"
  if (cat === "doc") return "\u{F0219}"
  return "\u{F0214}"
}

function formatBytes(bytes) {
  var n = Number(bytes)
  if (!isFinite(n) || n < 0) return ""
  if (n < 1024) return Math.round(n) + " B"
  if (n < 1024 * 1024) return (n / 1024).toFixed(n < 10240 ? 1 : 0) + " KB"
  if (n < 1024 * 1024 * 1024) return (n / (1024 * 1024)).toFixed(1) + " MB"
  return (n / (1024 * 1024 * 1024)).toFixed(2) + " GB"
}

function isSafePid(pid) {
  var n = Number(pid)
  return isFinite(n) && Math.floor(n) === n && n > 1 && n <= 4194304
}
