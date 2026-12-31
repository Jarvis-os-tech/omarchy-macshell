.pragma library

var DEFAULT_ORDER = [
  "clock",
  "calendar",
  "weather",
  "rings",
  "media",
  "notes",
  "tasks"
]

var DEFAULT_ENABLED = {
  clock: true,
  calendar: true,
  weather: true,
  rings: true,
  media: true,
  notes: true,
  tasks: true
}

var VALID_PRESETS = ["compact", "medium", "large"]
var VALID_SIDES = ["left", "right"]
var VALID_CLOCK_MODES = ["analog", "digital"]

var MAX_NOTE_LENGTH = 65536
var MAX_TASKS = 100
var MAX_TASK_TEXT = 200
var MAX_WEATHER_BYTES = 65536

function defaultState() {
  return {
    widgetsVisible: true,
    preset: "medium",
    side: "right",
    clockMode: "analog",
    weatherEnabled: false,
    noteWarmTint: true,
    order: DEFAULT_ORDER.slice(),
    positions: {},
    enabledMap: {
      clock: true,
      calendar: true,
      weather: true,
      rings: true,
      media: true,
      notes: true,
      tasks: true
    }
  }
}

function sanitizeOrder(list) {
  var seen = {}
  var out = []
  if (Array.isArray(list)) {
    for (var i = 0; i < list.length; i++) {
      var id = String(list[i] || "")
      if (DEFAULT_ORDER.indexOf(id) !== -1 && !seen[id]) {
        seen[id] = true
        out.push(id)
      }
    }
  }
  for (var j = 0; j < DEFAULT_ORDER.length; j++) {
    var fallbackId = DEFAULT_ORDER[j]
    if (!seen[fallbackId]) {
      seen[fallbackId] = true
      out.push(fallbackId)
    }
  }
  return out
}

function sanitizePositions(raw) {
  var out = {}
  if (!raw || typeof raw !== "object") return out
  var keys = Object.keys(raw)
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i]
    if (DEFAULT_ORDER.indexOf(k) === -1 && k !== "__header") continue
    var pt = raw[k]
    if (!pt || typeof pt !== "object") continue
    var px = Number(pt.x)
    var py = Number(pt.y)
    if (!isFinite(px) || !isFinite(py)) continue
    out[k] = {
      x: Math.round(Math.max(0, Math.min(16000, px))),
      y: Math.round(Math.max(0, Math.min(16000, py)))
    }
  }
  return out
}

function clampPosition(x, y, screenW, screenH, itemW, itemH, topMargin, pad) {
  var sw = (isFinite(screenW) && screenW > 0) ? screenW : 1280
  var sh = (isFinite(screenH) && screenH > 0) ? screenH : 720
  var iw = (isFinite(itemW) && itemW > 0) ? itemW : 288
  var ih = (isFinite(itemH) && itemH > 0) ? itemH : 120
  var tm = isFinite(topMargin) ? topMargin : 40
  var p = isFinite(pad) ? pad : 8
  var maxX = Math.max(p, sw - iw - p)
  var maxY = Math.max(tm, sh - ih - p)
  return {
    x: Math.round(Math.max(p, Math.min(maxX, x))),
    y: Math.round(Math.max(tm, Math.min(maxY, y)))
  }
}

function defaultCardPosition(id, visibleOrder, side, screenW, screenH, cardW, gap, topY, edgeMargin, estHeights) {
  var sw = (isFinite(screenW) && screenW > 0) ? screenW : 1280
  var sh = (isFinite(screenH) && screenH > 0) ? screenH : 720
  var w = (isFinite(cardW) && cardW > 0) ? cardW : 288
  var g = (isFinite(gap) && gap >= 0) ? gap : 10
  var em = isFinite(edgeMargin) ? edgeMargin : 18
  var bottomPad = 18
  var startX = side === "left" ? em : Math.max(em, sw - w - em)
  var colStep = side === "left" ? (w + g) : -(w + g)

  var col = 0
  var curY = topY
  var list = Array.isArray(visibleOrder) ? visibleOrder : DEFAULT_ORDER
  for (var i = 0; i < list.length; i++) {
    var cid = list[i]
    var h = (estHeights && isFinite(estHeights[cid]) && estHeights[cid] > 0) ? estHeights[cid] : 132
    if (curY > topY && (curY + h + bottomPad) > sh) {
      col += 1
      curY = topY
    }
    if (cid === id) {
      var x = startX + col * colStep
      return clampPosition(x, curY, sw, sh, w, h, topY, 8)
    }
    curY += h + g
  }
  return clampPosition(startX, topY, sw, sh, w, 120, topY, 8)
}

function sanitizeState(raw) {
  var base = defaultState()
  if (!raw || typeof raw !== "object") return base

  var obj = raw
  if (typeof obj.widgetsVisible === "boolean") base.widgetsVisible = obj.widgetsVisible
  if (typeof obj.preset === "string" && VALID_PRESETS.indexOf(obj.preset) !== -1) base.preset = obj.preset
  if (typeof obj.side === "string" && VALID_SIDES.indexOf(obj.side) !== -1) base.side = obj.side
  if (typeof obj.clockMode === "string" && VALID_CLOCK_MODES.indexOf(obj.clockMode) !== -1) base.clockMode = obj.clockMode
  if (typeof obj.weatherEnabled === "boolean") base.weatherEnabled = obj.weatherEnabled
  if (typeof obj.noteWarmTint === "boolean") base.noteWarmTint = obj.noteWarmTint
  base.order = sanitizeOrder(obj.order)
  base.positions = sanitizePositions(obj.positions)

  if (obj.enabledMap && typeof obj.enabledMap === "object") {
    for (var i = 0; i < DEFAULT_ORDER.length; i++) {
      var id = DEFAULT_ORDER[i]
      if (typeof obj.enabledMap[id] === "boolean") {
        base.enabledMap[id] = obj.enabledMap[id]
      }
    }
  }
  return base
}

function parseStateJson(text) {
  try {
    var raw = String(text || "")
    if (!raw || raw.length > 16384) return defaultState()
    return sanitizeState(JSON.parse(raw))
  } catch (e) {
    return defaultState()
  }
}

function presetMetrics(preset) {
  if (preset === "compact") {
    return {
      width: 248,
      gap: 8,
      pad: 10,
      radius: 18,
      clockDial: 76,
      clockDigitalPx: 30,
      calCellH: 18,
      ringSize: 46,
      artSize: 42,
      noteHeight: 54,
      tasksMaxHeight: 112
    }
  }
  if (preset === "large") {
    return {
      width: 332,
      gap: 12,
      pad: 14,
      radius: 24,
      clockDial: 108,
      clockDigitalPx: 42,
      calCellH: 24,
      ringSize: 64,
      artSize: 56,
      noteHeight: 92,
      tasksMaxHeight: 168
    }
  }
  return {
    width: 288,
    gap: 10,
    pad: 12,
    radius: 22,
    clockDial: 92,
    clockDigitalPx: 36,
    calCellH: 21,
    ringSize: 54,
    artSize: 48,
    noteHeight: 72,
    tasksMaxHeight: 136
  }
}

function clampString(value, maxLen) {
  var s = String(value === undefined || value === null ? "" : value)
  if (s.length > maxLen) return s.slice(0, maxLen)
  return s
}

function sanitizeTasks(list) {
  var out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length && out.length < MAX_TASKS; i++) {
    var item = list[i]
    if (!item || typeof item !== "object") continue
    var text = clampString(item.text, MAX_TASK_TEXT).replace(/\r|\n/g, " ").trim()
    if (!text) continue
    var id = clampString(item.id, 64).replace(/[^A-Za-z0-9._-]/g, "")
    if (!id) id = "t" + Date.now() + "_" + i
    out.push({
      id: id,
      text: text,
      done: !!item.done,
      createdAt: (typeof item.createdAt === "number" && isFinite(item.createdAt) && item.createdAt > 0) ? Math.floor(item.createdAt) : 0
    })
  }
  return out
}

function parseTasksJson(text) {
  try {
    var raw = String(text || "")
    if (!raw || raw.length > 65536) return []
    var parsed = JSON.parse(raw)
    if (Array.isArray(parsed)) return sanitizeTasks(parsed)
    if (parsed && Array.isArray(parsed.tasks)) return sanitizeTasks(parsed.tasks)
    return []
  } catch (e) {
    return []
  }
}

function weatherGlyphForCode(code, isNight) {
  var c = Number(code)
  if (!isFinite(c)) return isNight ? "\u{F0594}" : "\u{F0595}"
  // Thunderstorm (WMO 95-99 or wttr 200, 386-395)
  if (c >= 95 || c === 200 || (c >= 386 && c <= 395)) return "\u{F0593}"
  // Snow (WMO 71-77, 85-86 or wttr 227, 230, 323-338, 368-377)
  if ((c >= 71 && c <= 77) || c === 85 || c === 86 || c === 227 || c === 230 || (c >= 323 && c <= 338) || (c >= 368 && c <= 377)) return "\u{F0598}"
  // Rain/drizzle (WMO 51-67, 80-82 or wttr 176, 263-314, 353-365)
  if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c === 176 || (c >= 263 && c <= 314) || (c >= 353 && c <= 365)) return "\u{F0597}"
  // Fog (WMO 45, 48 or wttr 143, 248, 260)
  if (c === 45 || c === 48 || c === 143 || c === 248 || c === 260) return "\u{F0591}"
  // Overcast/cloudy (WMO 3 or wttr 119, 122)
  if (c === 3 || c === 119 || c === 122) return "\u{F0590}"
  // Partly cloudy (WMO 1, 2 or wttr 116)
  if (c === 1 || c === 2 || c === 116) return isNight ? "\u{F0594}" : "\u{F0595}"
  // Clear (WMO 0 or wttr 113)
  if (c === 0 || c === 113) return isNight ? "\u{F0594}" : "\u{F0599}"
  return isNight ? "\u{F0594}" : "\u{F0595}"
}

function weatherKeyForCode(code) {
  var c = Number(code)
  if (!isFinite(c)) return "weather.partlyCloudy"
  if (c >= 95 || c === 200 || (c >= 386 && c <= 395)) return "weather.storm"
  if ((c >= 71 && c <= 77) || c === 85 || c === 86 || c === 227 || c === 230 || (c >= 323 && c <= 338) || (c >= 368 && c <= 377)) return "weather.snow"
  if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c === 176 || (c >= 263 && c <= 314) || (c >= 353 && c <= 365)) return "weather.rain"
  if (c === 45 || c === 48 || c === 143 || c === 248 || c === 260) return "weather.fog"
  if (c === 3 || c === 119 || c === 122) return "weather.cloudy"
  if (c === 1 || c === 2 || c === 116) return "weather.partlyCloudy"
  if (c === 0 || c === 113) return "weather.clear"
  return "weather.partlyCloudy"
}

function parseWeatherCache(text) {
  try {
    var raw = String(text || "")
    if (!raw || raw.length > MAX_WEATHER_BYTES) return null
    var d = JSON.parse(raw)
    if (!d || typeof d !== "object") return null
    var temp = Number(d.tempC)
    if (!isFinite(temp) || temp < -90 || temp > 70) return null
    var feels = Number(d.feelsLikeC)
    var high = Number(d.highC)
    var low = Number(d.lowC)
    var wind = Number(d.windKmh)
    var hum = Number(d.humidity)
    var code = Number(d.code)
    var updatedAt = Number(d.updatedAt)
    return {
      city: clampString(d.city || "", 64).trim(),
      tempC: Math.round(temp),
      feelsLikeC: isFinite(feels) ? Math.round(feels) : Math.round(temp),
      highC: isFinite(high) ? Math.round(high) : Math.round(temp),
      lowC: isFinite(low) ? Math.round(low) : Math.round(temp),
      windKmh: isFinite(wind) ? Math.max(0, Math.min(400, Math.round(wind))) : 0,
      humidity: isFinite(hum) ? Math.max(0, Math.min(100, Math.round(hum))) : 0,
      code: isFinite(code) ? Math.round(code) : 116,
      condition: clampString(d.condition || "", 48).trim(),
      isNight: !!d.isNight,
      updatedAt: (isFinite(updatedAt) && updatedAt > 0) ? Math.floor(updatedAt) : 0
    }
  } catch (e) {
    return null
  }
}

function isSafeImageUrl(url) {
  var u = String(url || "").trim()
  if (!u || u.length > 2048) return false
  return u.indexOf("file://") === 0 || u.indexOf("https://") === 0 || u.indexOf("http://") === 0
}

function isProxyPlayer(player) {
  var dbusName = String(player && player.dbusName || "").toLowerCase()
  var desktopEntry = String(player && player.desktopEntry || "").toLowerCase()
  return dbusName.indexOf("playerctld") !== -1 || desktopEntry === "playerctld"
}

function hasPlayerMeta(player) {
  return !!(player && (player.trackTitle || player.trackArtist || player.trackAlbum || player.trackArtUrl))
}

function pickActivePlayer(players) {
  if (!players || !players.length) return null
  var best = null
  var bestScore = -1
  for (var i = 0; i < players.length; i++) {
    var p = players[i]
    if (!p) continue
    var score = 0
    if (p.isPlaying) score += 100
    if (hasPlayerMeta(p)) score += 20
    if (p.trackTitle) score += 10
    if (p.trackArtUrl) score += 5
    if (p.canTogglePlaying || p.canPlay || p.canPause) score += 4
    if (!isProxyPlayer(p)) score += 2
    if (score > bestScore) {
      bestScore = score
      best = p
    }
  }
  return best
}

function buildCalendarCells(year, month, firstDayOfWeek) {
  var startOffset = (new Date(year, month, 1).getDay() - firstDayOfWeek + 7) % 7
  var daysInMonth = new Date(year, month + 1, 0).getDate()
  var cells = []
  for (var i = 0; i < startOffset; i++) cells.push(0)
  for (var d = 1; d <= daysInMonth; d++) cells.push(d)
  while (cells.length % 7 !== 0) cells.push(0)
  return cells
}

function sanitizeTooltipText(raw) {
  return String(raw === undefined || raw === null ? "" : raw)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/[\r\n\t]+/g, " ")
    .trim()
}
