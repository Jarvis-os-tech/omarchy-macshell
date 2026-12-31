.pragma library

var CORNERS = ["topLeft", "topRight", "bottomLeft", "bottomRight"]

var DEFAULT_DELAY_MS = 320
var MIN_DELAY_MS = 50
var MAX_DELAY_MS = 2000
var COOLDOWN_MS = 1000
var TRIGGER_SIZE_PX = 6
var GLOW_SIZE_PX = 36

var DEFAULT_CORNERS = {
  topLeft: "mission-control",
  topRight: "notifications",
  bottomLeft: "launchpad",
  bottomRight: "widgets-gallery"
}

var ACTION_ARGV = {
  "mission-control": ["omarchy-shell", "wacos-overlays", "missionControl"],
  "notifications": ["omarchy-shell", "wacos-overlays", "notifications"],
  "launchpad": ["omarchy-shell", "macshell.wacos-launchpad", "toggle"],
  "widgets-gallery": ["omarchy-shell", "macshell.wacos-widgets", "toggleGallery"],
  "spotlight": ["omarchy-shell", "macshell.wacos-spotlight", "toggle"],
  "control-center": ["omarchy-shell", "macshell.wacos-control-center", "toggle"],
  "spaces": ["omarchy-shell", "wacos-overlays", "spaces"],
  "app-switcher": ["omarchy-shell", "wacos-overlays", "appSwitcher"],
  "lock": ["omarchy-system-lock"],
  "none": null
}

var VALID_ACTIONS = [
  "mission-control",
  "notifications",
  "launchpad",
  "widgets-gallery",
  "spotlight",
  "control-center",
  "spaces",
  "app-switcher",
  "lock",
  "none"
]

var CORNER_ALIASES = {
  topleft: "topLeft",
  "top-left": "topLeft",
  top_left: "topLeft",
  tl: "topLeft",
  topright: "topRight",
  "top-right": "topRight",
  top_right: "topRight",
  tr: "topRight",
  bottomleft: "bottomLeft",
  "bottom-left": "bottomLeft",
  bottom_left: "bottomLeft",
  bl: "bottomLeft",
  bottomright: "bottomRight",
  "bottom-right": "bottomRight",
  bottom_right: "bottomRight",
  br: "bottomRight"
}

var ACTION_ALIASES = {
  "mission-control": "mission-control",
  missioncontrol: "mission-control",
  mission_control: "mission-control",
  mission: "mission-control",
  notifications: "notifications",
  "notification-center": "notifications",
  notificationcenter: "notifications",
  launchpad: "launchpad",
  "widgets-gallery": "widgets-gallery",
  widgetsgallery: "widgets-gallery",
  widgets_gallery: "widgets-gallery",
  widgets: "widgets-gallery",
  spotlight: "spotlight",
  "control-center": "control-center",
  controlcenter: "control-center",
  control_center: "control-center",
  spaces: "spaces",
  "app-switcher": "app-switcher",
  appswitcher: "app-switcher",
  app_switcher: "app-switcher",
  lock: "lock",
  none: "none"
}

function defaultCornersCopy() {
  return {
    topLeft: DEFAULT_CORNERS.topLeft,
    topRight: DEFAULT_CORNERS.topRight,
    bottomLeft: DEFAULT_CORNERS.bottomLeft,
    bottomRight: DEFAULT_CORNERS.bottomRight
  }
}

function defaultConfig() {
  return {
    active: true,
    delayMs: DEFAULT_DELAY_MS,
    corners: defaultCornersCopy()
  }
}

function normalizeCorner(raw) {
  var key = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase()
  return CORNER_ALIASES.hasOwnProperty(key) ? CORNER_ALIASES[key] : ""
}

function normalizeAction(raw) {
  var key = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase()
  return ACTION_ALIASES.hasOwnProperty(key) ? ACTION_ALIASES[key] : ""
}

function actionArgv(action) {
  var norm = normalizeAction(action)
  if (!norm || !ACTION_ARGV.hasOwnProperty(norm)) return null
  var template = ACTION_ARGV[norm]
  if (!template) return null
  return template.slice()
}

function parseBoolFlag(raw) {
  if (raw === true || raw === false) return raw
  var s = String(raw === undefined || raw === null ? "" : raw).trim().toLowerCase()
  if (s === "1" || s === "true" || s === "yes" || s === "on") return true
  if (s === "0" || s === "false" || s === "no" || s === "off") return false
  return null
}

function parseDelayMs(raw) {
  var s = String(raw === undefined || raw === null ? "" : raw).trim()
  if (!/^\d+$/.test(s)) return null
  var n = parseInt(s, 10)
  if (!isFinite(n)) return null
  return Math.max(MIN_DELAY_MS, Math.min(MAX_DELAY_MS, n))
}

function sanitizeConfig(raw) {
  var out = defaultConfig()
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return out

  if (raw.hasOwnProperty("active")) {
    var flag = parseBoolFlag(raw.active)
    if (flag !== null) out.active = flag
  } else if (raw.hasOwnProperty("enabled")) {
    var legacyFlag = parseBoolFlag(raw.enabled)
    if (legacyFlag !== null) out.active = legacyFlag
  }

  if (raw.hasOwnProperty("delayMs")) {
    var parsedDelay = (typeof raw.delayMs === "number" && isFinite(raw.delayMs))
      ? Math.max(MIN_DELAY_MS, Math.min(MAX_DELAY_MS, Math.round(raw.delayMs)))
      : parseDelayMs(raw.delayMs)
    if (parsedDelay !== null) out.delayMs = parsedDelay
  }

  if (raw.corners && typeof raw.corners === "object" && !Array.isArray(raw.corners)) {
    for (var i = 0; i < CORNERS.length; i++) {
      var corner = CORNERS[i]
      if (raw.corners.hasOwnProperty(corner)) {
        var normAction = normalizeAction(raw.corners[corner])
        if (normAction) out.corners[corner] = normAction
      }
    }
  }

  return out
}

function parseConfigJson(text) {
  var s = String(text || "").trim()
  if (!s || s.length > 16384) return defaultConfig()
  try {
    return sanitizeConfig(JSON.parse(s))
  } catch (e) {
    return defaultConfig()
  }
}

function copyCorners(map) {
  var out = defaultCornersCopy()
  if (!map || typeof map !== "object") return out
  for (var i = 0; i < CORNERS.length; i++) {
    var c = CORNERS[i]
    var norm = normalizeAction(map[c])
    if (norm) out[c] = norm
  }
  return out
}
