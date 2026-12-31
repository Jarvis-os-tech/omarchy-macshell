.pragma library

// Pure helper utilities for macshell.wacos-bar (no Qt item or shell dependencies).

function clampText(value, maxLen) {
  var limit = maxLen > 0 ? maxLen : 64
  var s = String(value || "").replace(/[\r\n\t]+/g, " ").trim()
  if (s.length <= limit) return s
  return s.slice(0, Math.max(1, limit - 1)).trim() + "…"
}

// Neutralize HTML/markup-shaped text before passing to any external tooltip sink.
function stripMarkup(value) {
  return String(value || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
}

var APP_NAME_MAP = {
  "com.microsoft.vscode": "VS Code",
  "code": "VS Code",
  "code-oss": "VS Code",
  "org.mozilla.firefox": "Firefox",
  "firefox": "Firefox",
  "google-chrome": "Chrome",
  "chromium": "Chromium",
  "brave-browser": "Brave",
  "foot": "Foot",
  "footclient": "Foot",
  "alacritty": "Alacritty",
  "kitty": "Kitty",
  "com.mitchellh.ghostty": "Ghostty",
  "folio": "Folio",
  "org.gnome.nautilus": "Files",
  "thunar": "Files",
  "obsidian": "Obsidian",
  "omawrite": "Omawrite",
  "omaview": "Omaview",
  "omacalc": "Omacalc",
  "wacos-settings": "System Settings",
  "wacos-force-quit": "Force Quit",
  "wacos-time-machine": "Time Machine",
  "wacos-calendar": "Calendar",
  "wacos-photo-booth": "Photo Booth",
  "discord": "Discord",
  "spotify": "Spotify",
  "slack": "Slack",
  "telegramdesktop": "Telegram",
  "org.telegram.desktop": "Telegram"
}

function shortAppName(appId, title, fallback) {
  var rawId = String(appId || "").trim()
  var lowId = rawId.toLowerCase()
  if (APP_NAME_MAP[lowId]) return APP_NAME_MAP[lowId]

  if (rawId.length > 0) {
    // Strip reverse-DNS prefixes like org.gnome.TextEditor -> TextEditor
    var parts = rawId.split(".")
    var last = parts[parts.length - 1]
    if (APP_NAME_MAP[last.toLowerCase()]) return APP_NAME_MAP[last.toLowerCase()]
    var pretty = last.replace(/[-_]+/g, " ").trim()
    if (pretty.length > 0) {
      return clampText(pretty.charAt(0).toUpperCase() + pretty.slice(1), 22)
    }
  }

  var rawTitle = String(title || "").trim()
  if (rawTitle.length > 0) {
    // Prefer the trailing segment when formatted like "doc.txt — App"
    var segs = rawTitle.split(/\s+[—–-]\s+/)
    var chosen = segs.length > 1 ? segs[segs.length - 1] : rawTitle
    return clampText(chosen, 22)
  }

  return String(fallback || "Desktop")
}

function shortLayout(name) {
  var s = String(name || "").trim()
  if (!s) return ""
  var low = s.toLowerCase()
  var paren = /\(([^)]{1,12})\)/.exec(s)
  if (paren && paren[1]) {
    var inner = paren[1].trim().toUpperCase()
    if (inner === "US" || inner === "UK" || inner === "GB" || inner === "BR" || inner === "DE" || inner === "FR" || inner === "ES" || inner === "IT" || inner === "JP" || inner === "IN" || inner === "RU" || inner === "PT" || inner === "CA") {
      return inner
    }
    return inner.slice(0, 2)
  }
  if (low.indexOf("english") === 0) return "EN"
  if (low.indexOf("portuguese") === 0) return "PT"
  if (low.indexOf("spanish") === 0) return "ES"
  if (low.indexOf("french") === 0) return "FR"
  if (low.indexOf("german") === 0) return "DE"
  if (low.indexOf("japanese") === 0) return "JA"
  if (low.indexOf("hindi") === 0) return "HI"
  if (low.indexOf("russian") === 0) return "RU"
  return s.slice(0, 2).toUpperCase()
}

function wifiIcon(kind, wifiEnabled, strength) {
  if (kind === "ethernet") return "\u{F0200}"
  if (!wifiEnabled || kind === "disconnected") return "\u{F092E}"
  var s = Number(strength) || 0
  if (s >= 75) return "\u{F0928}"
  if (s >= 50) return "\u{F0925}"
  if (s >= 25) return "\u{F0922}"
  return "\u{F091F}"
}

function bluetoothIcon(hasAdapter, powered, connectedCount) {
  if (!hasAdapter || !powered) return "\u{F00B2}"
  if ((Number(connectedCount) || 0) > 0) return "\u{F00B1}"
  return "\u{F00AF}"
}

function batteryIcon(isPresent, percentage, onBattery, fullyCharged) {
  if (!isPresent) return ""
  var p = Math.max(0, Math.min(1, Number(percentage) || 0))
  var idx = Math.max(0, Math.min(9, Math.floor(p * 10)))
  var chargingIcons = [
    "\u{F089C}", "\u{F0086}", "\u{F0087}", "\u{F0088}", "\u{F089D}",
    "\u{F0089}", "\u{F089E}", "\u{F008A}", "\u{F008B}", "\u{F0085}"
  ]
  var dischargingIcons = [
    "\u{F007A}", "\u{F007B}", "\u{F007C}", "\u{F007D}", "\u{F007E}",
    "\u{F007F}", "\u{F0080}", "\u{F0081}", "\u{F0082}", "\u{F0079}"
  ]
  if (fullyCharged) return "\u{F0085}"
  if (!onBattery) return chargingIcons[idx]
  return dischargingIcons[idx]
}

function audioIcon(hasSink, muted, volume, isHeadphones) {
  if (!hasSink) return "\u{F0581}"
  if (isHeadphones) return "\u{F02CB}"
  if (muted) return "\u{F0581}"
  var v = Number(volume) || 0
  if (v >= 0.66) return "\u{F057E}"
  if (v >= 0.33) return "\u{F0580}"
  if (v > 0) return "\u{F057F}"
  return "\u{F0581}"
}

function extractCompactTemp(statusText) {
  var s = String(statusText || "").trim()
  if (!s) return ""
  var m = /([+-]?\d{1,3}(?:\.\d+)?\s*°\s*[CF]?)/.exec(s)
  return m ? m[1].replace(/\s+/g, "") : ""
}

function weatherGlyph(statusText) {
  var s = String(statusText || "").toLowerCase()
  if (s.indexOf("thunder") >= 0 || s.indexOf("storm") >= 0) return "\u{F0593}"
  if (s.indexOf("snow") >= 0 || s.indexOf("sleet") >= 0) return "\u{F0598}"
  if (s.indexOf("rain") >= 0 || s.indexOf("drizzle") >= 0 || s.indexOf("shower") >= 0) return "\u{F0597}"
  if (s.indexOf("fog") >= 0 || s.indexOf("mist") >= 0 || s.indexOf("haze") >= 0) return "\u{F0591}"
  if (s.indexOf("clear") >= 0 || s.indexOf("sun") >= 0) return "\u{F0599}"
  if (s.indexOf("partly") >= 0) return "\u{F0595}"
  return "\u{F0590}"
}

function formatDurationSeconds(seconds) {
  var s = Math.max(0, Math.floor(Number(seconds) || 0))
  if (s <= 0) return ""
  var h = Math.floor(s / 3600)
  var m = Math.floor((s % 3600) / 60)
  if (h > 0 && m > 0) return h + "h " + m + "m"
  if (h > 0) return h + "h"
  return Math.max(1, m) + "m"
}

function cleanTrayTitle(item, fallback) {
  if (!item) return String(fallback || "Tray App")
  var raw = String(item.tooltipTitle || item.title || item.id || "").trim()
  if (!raw) return String(fallback || "Tray App")
  return clampText(raw, 28)
}

function parseKvLines(raw) {
  var out = {}
  var lines = String(raw || "").split(/\r?\n/)
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    var idx = line.indexOf("=")
    if (idx <= 0) continue
    var k = line.slice(0, idx).trim()
    var v = line.slice(idx + 1).trim()
    if (k.length > 0 && k.length <= 40) out[k] = clampText(v, 96)
  }
  return out
}

function parsePowerProfiles(raw) {
  var list = []
  var active = ""
  var lines = String(raw || "").split(/\r?\n/)
  var allowed = { "power-saver": true, "balanced": true, "performance": true }
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (!line) continue
    var parts = line.split("\t")
    var name = String(parts[0] || "").trim()
    if (!allowed[name]) continue
    list.push(name)
    if (parts[1] === "1") active = name
  }
  return { profiles: list, active: active }
}

function parseKeyboards(rawJson) {
  try {
    var data = JSON.parse(String(rawJson || "{}"))
    var kbds = Array.isArray(data.keyboards) ? data.keyboards : []
    var best = null
    for (var i = 0; i < kbds.length; i++) {
      var k = kbds[i]
      if (!k || !k.name) continue
      var n = String(k.name).toLowerCase()
      if (n.indexOf("power-button") >= 0 || n.indexOf("sleep-button") >= 0 || n.indexOf("video-bus") >= 0 || n.indexOf("avrcp") >= 0 || n.indexOf("virtual") >= 0) {
        continue
      }
      if (!best || k.main) best = k
    }
    if (!best) return { name: "", layout: "", count: 0 }
    var rules = String(best.layout || "").split(",").filter(function(x) { return x.trim().length > 0 })
    return {
      name: String(best.name || ""),
      layout: clampText(best.active_keymap || rules[0] || "", 48),
      count: Math.max(rules.length, 1)
    }
  } catch (e) {
    return { name: "", layout: "", count: 0 }
  }
}

function isAllowedProfile(name) {
  return name === "power-saver" || name === "balanced" || name === "performance"
}

function safeWorkspaceId(id) {
  var n = Math.floor(Number(id))
  return (isFinite(n) && n > 0 && n <= 99) ? n : 0
}
