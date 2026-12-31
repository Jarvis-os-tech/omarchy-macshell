.pragma library

var MODULE_IDS = [
  "connectivity",
  "focus",
  "display",
  "sound",
  "media",
  "utilities"
]

var DEFAULT_CONFIG = {
  version: 1,
  modules: {
    connectivity: true,
    focus: true,
    display: true,
    sound: true,
    media: true,
    utilities: true
  },
  lastDarkTheme: "Macshell",
  lastLightTheme: "Catppuccin Latte"
}

var VALID_VIEWS = [
  "main",
  "wifi",
  "bluetooth",
  "focus",
  "display",
  "sound",
  "battery",
  "edit"
]

function sanitizeThemeName(name, fallback) {
  var s = String(name || "").trim()
  if (!s || s.length > 64) return fallback
  if (!/^[A-Za-z0-9 _.-]+$/.test(s)) return fallback
  return s
}

function resolveAppearanceTarget(currentThemeName, currentThemeMode, lastDarkTheme, lastLightTheme) {
  var current = sanitizeThemeName(currentThemeName, "")
  if (current === "Macshell") {
    return { themeName: "Macshell Light", themeMode: "light" }
  }
  if (current === "Macshell Light") {
    return { themeName: "Macshell", themeMode: "dark" }
  }
  var wantLight = (currentThemeMode !== "light")
  return {
    themeName: wantLight
      ? sanitizeThemeName(lastLightTheme, "Catppuccin Latte")
      : sanitizeThemeName(lastDarkTheme, "Macshell"),
    themeMode: wantLight ? "light" : "dark"
  }
}

function defaultConfig() {
  return {
    version: 1,
    modules: {
      connectivity: true,
      focus: true,
      display: true,
      sound: true,
      media: true,
      utilities: true
    },
    lastDarkTheme: DEFAULT_CONFIG.lastDarkTheme,
    lastLightTheme: DEFAULT_CONFIG.lastLightTheme
  }
}

function parseConfig(rawText) {
  var cfg = defaultConfig()
  var s = String(rawText || "").trim()
  if (!s || s.length > 16384) return cfg
  try {
    var parsed = JSON.parse(s)
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return cfg
    if (parsed.modules && typeof parsed.modules === "object") {
      for (var i = 0; i < MODULE_IDS.length; i++) {
        var id = MODULE_IDS[i]
        if (typeof parsed.modules[id] === "boolean") {
          cfg.modules[id] = parsed.modules[id]
        }
      }
    }
    if (typeof parsed.lastDarkTheme === "string") {
      cfg.lastDarkTheme = sanitizeThemeName(parsed.lastDarkTheme, DEFAULT_CONFIG.lastDarkTheme)
    }
    if (typeof parsed.lastLightTheme === "string") {
      cfg.lastLightTheme = sanitizeThemeName(parsed.lastLightTheme, DEFAULT_CONFIG.lastLightTheme)
    }
  } catch (e) {
    return defaultConfig()
  }
  return cfg
}

function serializeConfig(cfg) {
  var out = defaultConfig()
  if (cfg && cfg.modules) {
    for (var i = 0; i < MODULE_IDS.length; i++) {
      var id = MODULE_IDS[i]
      if (typeof cfg.modules[id] === "boolean") {
        out.modules[id] = cfg.modules[id]
      }
    }
  }
  if (cfg && typeof cfg.lastDarkTheme === "string") {
    out.lastDarkTheme = sanitizeThemeName(cfg.lastDarkTheme, DEFAULT_CONFIG.lastDarkTheme)
  }
  if (cfg && typeof cfg.lastLightTheme === "string") {
    out.lastLightTheme = sanitizeThemeName(cfg.lastLightTheme, DEFAULT_CONFIG.lastLightTheme)
  }
  return JSON.stringify(out, null, 2) + "\n"
}

function normalizeView(viewName) {
  var v = String(viewName || "main").trim().toLowerCase()
  for (var i = 0; i < VALID_VIEWS.length; i++) {
    if (VALID_VIEWS[i] === v) return v
  }
  return "main"
}

function clampString(value, maxLen) {
  var s = String(value || "").replace(/[\u0000-\u001F\u007F]/g, " ").trim()
  if (maxLen > 0 && s.length > maxLen) return s.slice(0, maxLen)
  return s
}

function parseStatusProbe(rawText) {
  var res = {}
  var lines = String(rawText || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    var eq = line.indexOf("=")
    if (eq <= 0) continue
    var key = line.slice(0, eq).trim()
    var val = line.slice(eq + 1).trim()
    res[key] = val
  }
  return res
}

function parseWifiStatusJson(rawText) {
  var s = String(rawText || "").trim()
  if (!s || s.length > 16384) return null
  try {
    var obj = JSON.parse(s)
    if (!obj || typeof obj !== "object" || Array.isArray(obj)) return null
    return {
      radioOn: obj.radio === "on",
      available: !!obj.available,
      connected: !!obj.connected,
      ssid: clampString(obj.ssid, 64),
      ip: clampString(obj.ip, 45),
      band: clampString(obj.band, 8),
      signal: Math.max(0, Math.min(100, Math.round(Number(obj.signal) || 0))),
      device: clampString(obj.device, 32)
    }
  } catch (e) {
    return null
  }
}

function parseWifiListJson(rawText) {
  var s = String(rawText || "").trim()
  if (!s || s.length > 65536) return []
  try {
    var arr = JSON.parse(s)
    if (!Array.isArray(arr)) return []
    var out = []
    var seen = {}
    var limit = Math.min(arr.length, 32)
    for (var i = 0; i < limit; i++) {
      var item = arr[i]
      if (!item || typeof item !== "object") continue
      var ssid = clampString(item.ssid, 64)
      if (!ssid || seen[ssid]) continue
      seen[ssid] = true
      var sec = clampString(item.security, 32)
      out.push({
        ssid: ssid,
        signal: Math.max(0, Math.min(100, Math.round(Number(item.signal) || 0))),
        security: sec,
        isOpen: !sec || sec.toLowerCase() === "open",
        connected: !!item.connected,
        known: !!item.known
      })
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.known !== b.known) return a.known ? -1 : 1
      return b.signal - a.signal
    })
    return out
  } catch (e) {
    return []
  }
}

function parsePowerProfiles(rawText) {
  var lines = String(rawText || "").split("\n")
  var allowed = { "power-saver": true, "balanced": true, "performance": true }
  var out = []
  var seen = {}
  for (var i = 0; i < lines.length; i++) {
    var p = lines[i].trim()
    if (!p || !allowed[p] || seen[p]) continue
    seen[p] = true
    out.push(p)
  }
  return out
}

function wifiSignalGlyph(signal, connected) {
  if (!connected && signal <= 0) return "\u{F05AA}"
  return "\u{F05A9}"
}

function volumeGlyph(muted, level) {
  if (muted || level <= 0.001) return "\u{F075F}"
  if (level < 0.34) return "\u{F057F}"
  if (level < 0.67) return "\u{F0580}"
  return "\u{F057E}"
}

function batteryGlyph(pct, charging) {
  if (charging) return "\u{F0084}"
  if (pct >= 85) return "\u{F0079}"
  if (pct >= 60) return "\u{F0081}"
  if (pct >= 35) return "\u{F007E}"
  return "\u{F007B}"
}

function sinkGlyph(node) {
  if (!node) return "\u{F04C3}"
  var text = (String(node.name || "") + " " + String(node.description || "") + " " + String(node.nickname || "")).toLowerCase()
  if (text.indexOf("hdmi") >= 0 || text.indexOf("displayport") >= 0 || text.indexOf("tv") >= 0) {
    return "\u{F0502}"
  }
  if (text.indexOf("headphone") >= 0 || text.indexOf("headset") >= 0 || text.indexOf("earbud") >= 0 || text.indexOf("airdopes") >= 0 || text.indexOf("bluez") >= 0) {
    return "\u{F02CB}"
  }
  return "\u{F04C3}"
}

function sinkLabel(node, fallback) {
  if (!node) return fallback || ""
  var raw = node.nickname || node.description || node.name || fallback || ""
  return clampString(String(raw).replace(/^Built-in Audio\s*/i, ""), 60)
}

function btDeviceLabel(device, fallback) {
  if (!device) return fallback || ""
  var name = device.name || device.deviceName || device.address || fallback || ""
  return clampString(name, 48)
}

function btDeviceGlyph(device) {
  if (!device) return "\u{F00AF}"
  var label = String(device.name || device.deviceName || "").toLowerCase()
  if (label.indexOf("head") >= 0 || label.indexOf("pod") >= 0 || label.indexOf("buds") >= 0 || label.indexOf("airdope") >= 0 || label.indexOf("audio") >= 0) {
    return "\u{F02CB}"
  }
  return device.connected ? "\u{F00B1}" : "\u{F00AF}"
}

function formatClockHHMM(dateObj) {
  var h = dateObj.getHours()
  var m = dateObj.getMinutes()
  return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m
}
