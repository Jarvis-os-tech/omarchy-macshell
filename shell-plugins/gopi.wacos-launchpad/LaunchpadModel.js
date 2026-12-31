.pragma library

var CATEGORIES = [
  { id: "all", labelKey: "category.all", glyph: "\u{F003B}" },
  { id: "productivity", labelKey: "category.productivity", glyph: "\u{F0219}" },
  { id: "internet", labelKey: "category.internet", glyph: "\u{F059F}" },
  { id: "media", labelKey: "category.media", glyph: "\u{F040A}" },
  { id: "system", labelKey: "category.system", glyph: "\u{F0493}" },
  { id: "dev", labelKey: "category.dev", glyph: "\u{F0174}" },
  { id: "utilities", labelKey: "category.utilities", glyph: "\u{F051F}" }
]

var CATEGORY_META = {
  all: CATEGORIES[0],
  productivity: CATEGORIES[1],
  internet: CATEGORIES[2],
  media: CATEGORIES[3],
  system: CATEGORIES[4],
  dev: CATEGORIES[5],
  utilities: CATEGORIES[6]
}

// WacOS launchpad.rs inspired fallback keywords for entries without explicit XDG categories.
var KEYWORD_RULES = [
  {
    id: "dev",
    words: [
      "visual studio", "vscode", "code", "neovim", "nvim", "vim", "emacs",
      "git", "python", "node", "rust", "cargo", "android studio", "intellij",
      "pycharm", "webstorm", "goland", "clion", "docker", "podman", "cursor",
      "zed", "postman", "insomnia", "sql", "dbeaver", "unity", "unreal",
      "godot", "cmake", "compiler", "debugger", "sdk", "developer", "ide",
      "qt creator", "qt designer", "claude", "codex"
    ]
  },
  {
    id: "internet",
    words: [
      "firefox", "chrome", "chromium", "brave", "vivaldi", "opera", "edge",
      "safari", "zen browser", "librewolf", "tor browser", "browser",
      "thunderbird", "mail", "email", "outlook", "geary", "discord",
      "telegram", "whatsapp", "signal", "slack", "element", "matrix",
      "zoom", "teams", "skype", "qbittorrent", "transmission", "network"
    ]
  },
  {
    id: "media",
    words: [
      "spotify", "vlc", "mpv", "music", "audio", "video", "movie", "player",
      "youtube", "netflix", "twitch", "plex", "kodi", "obs", "audacity",
      "blender", "gimp", "krita", "inkscape", "darktable", "kdenlive",
      "davinci", "figma", "canva", "photo", "photos", "image viewer",
      "camera", "photo booth", "podcast", "rhythmbox", "elisa", "loupe",
      "pavucontrol", "volume", "sound", "equalizer", "screenshot", "record"
    ]
  },
  {
    id: "productivity",
    words: [
      "libreoffice", "onlyoffice", "word", "excel", "powerpoint", "writer",
      "calc", "impress", "office", "notion", "obsidian", "logseq", "notes",
      "note", "calendar", "todo", "reminders", "tasks", "pdf", "acrobat",
      "evince", "okular", "zathura", "folio", "document", "markdown",
      "typora", "joplin", "anki", "calibre", "textedit", "gedit", "kate"
    ]
  },
  {
    id: "system",
    words: [
      "settings", "system settings", "preferences", "control panel",
      "system monitor", "activity monitor", "task manager", "btop", "htop",
      "force quit", "time machine", "snapshot", "backup", "disk", "gparted",
      "partition", "bluetooth", "wifi", "firewall", "security", "keychain",
      "keepass", "bitwarden", "password", "flatseal", "driver", "update",
      "display", "monitor", "power", "hyprland", "omarchy", "nvidia"
    ]
  },
  {
    id: "utilities",
    words: [
      "terminal", "alacritty", "foot", "kitty", "ghostty", "wezterm",
      "konsole", "gnome-terminal", "console", "shell", "calculator",
      "omacalc", "clock", "timer", "weather", "maps", "archive", "7-zip",
      "zip", "unzip", "file manager", "nautilus", "dolphin", "thunar",
      "files", "finder", "viewer", "font", "character", "clipboard",
      "emoji", "color picker", "screenshot", "snip", "tool", "utility"
    ]
  }
]

function joinArray(value) {
  if (!value) return ""
  try {
    if (Array.isArray(value)) return value.join(" ")
    if (typeof value.join === "function") return value.join(" ")
    if (typeof value.length === "number" && typeof value !== "string") {
      var out = []
      for (var i = 0; i < value.length; i++) out.push(String(value[i]))
      return out.join(" ")
    }
  } catch (e) {
  }
  return String(value)
}

function normalizeDesktopId(id) {
  var value = String(id || "").trim()
  if (value.slice(-8) === ".desktop") value = value.slice(0, -8)
  return value
}

function classifyCategory(entry) {
  var rawCats = joinArray(entry ? entry.categories : "").toLowerCase()
  var cats = rawCats.split(/[;\s,]+/)

  function hasCat(list) {
    for (var i = 0; i < list.length; i++) {
      if (cats.indexOf(list[i]) >= 0) return true
    }
    return false
  }

  if (hasCat(["development", "ide", "building", "debugger", "revisioncontrol", "database", "programming"])) {
    return "dev"
  }
  if (hasCat(["network", "webbrowser", "email", "chat", "instantmessaging", "p2p", "filetransfer", "remoteaccess", "telephony"])) {
    return "internet"
  }
  if (hasCat(["audiovideo", "audio", "video", "music", "player", "recorder", "tv", "graphics", "photography", "2dgraphics", "3dgraphics", "rastergraphics", "vectorgraphics"])) {
    return "media"
  }
  if (hasCat(["office", "wordprocessor", "spreadsheet", "presentation", "calendar", "contactmanagement", "publishing", "viewer", "texteditor"])) {
    return "productivity"
  }
  if (hasCat(["system", "settings", "desktopsettings", "hardwaresettings", "packagemanager", "security", "monitor"])) {
    return "system"
  }
  if (hasCat(["utility", "terminalemulator", "filemanager", "calculator", "archiving", "compression", "accessibility", "clock"])) {
    return "utilities"
  }

  var hay = " " + [
    entry && entry.name ? entry.name : "",
    entry && entry.genericName ? entry.genericName : "",
    entry && entry.comment ? entry.comment : "",
    entry && entry.id ? entry.id : "",
    joinArray(entry ? entry.keywords : "")
  ].join(" ").toLowerCase() + " "

  for (var r = 0; r < KEYWORD_RULES.length; r++) {
    var rule = KEYWORD_RULES[r]
    for (var w = 0; w < rule.words.length; w++) {
      if (hay.indexOf(rule.words[w]) >= 0) return rule.id
    }
  }
  return "utilities"
}

function categoryMeta(categoryId) {
  return CATEGORY_META[categoryId] || CATEGORY_META.utilities
}

function categoryLabelKey(categoryId) {
  return categoryMeta(categoryId).labelKey
}

function fallbackGlyph(categoryId) {
  return categoryMeta(categoryId).glyph
}

function wordList(value) {
  return String(value || "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[._:/\\-]+/g, " ")
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter(function(w) { return w.length > 0 })
}

function scoreMatch(item, query) {
  if (!query) return 100
  var q = String(query).trim().toLowerCase()
  if (!q) return 100

  var title = item.titleLower
  var terms = q.split(/\s+/).filter(function(t) { return t.length > 0 })
  var total = 0

  for (var t = 0; t < terms.length; t++) {
    var term = terms[t]
    var score = -1
    if (title === term) score = 1200
    else if (title.indexOf(term) === 0) score = 1000 - Math.min(200, title.length)
    else if (title.indexOf(" " + term) >= 0) score = 840 - title.indexOf(" " + term)
    else if (title.indexOf(term) > 0) score = 720 - title.indexOf(term)
    else if (item.acronym.indexOf(term) === 0 && term.length >= 2) score = 640
    else if (item.idLower.indexOf(term) === 0) score = 580
    else if (item.idLower.indexOf(term) > 0) score = 500 - Math.min(100, item.idLower.indexOf(term))
    else if (item.keywordsLower.indexOf(term) >= 0) score = 460
    else if (item.commentLower.indexOf(term) >= 0) score = 400
    else if (item.categoriesLower.indexOf(term) >= 0) score = 340
    else if (item.searchText.indexOf(term) >= 0) score = 260

    if (score < 0) return -1
    total += score
  }
  return total
}

function iconCandidates(rawIcon, desktopId) {
  var list = []
  var icon = String(rawIcon || "").trim()
  var normId = normalizeDesktopId(desktopId)
  if (icon) list.push(icon)
  if (normId && list.indexOf(normId) < 0) list.push(normId)
  if (normId) {
    var low = normId.toLowerCase()
    if (list.indexOf(low) < 0) list.push(low)
    var parts = low.split(".")
    var tail = parts[parts.length - 1]
    if (tail && list.indexOf(tail) < 0) list.push(tail)
  }
  return list
}

function filterAndSort(entries, query, categoryId, pinnedIds, iconResolver) {
  var q = String(query || "").trim().toLowerCase()
  var cat = categoryId || "all"
  var pinnedSet = {}
  var pList = Array.isArray(pinnedIds) ? pinnedIds : []
  for (var p = 0; p < pList.length; p++) {
    var pid = normalizeDesktopId(pList[p]).toLowerCase()
    if (pid) pinnedSet[pid] = true
  }

  var hits = []
  var counts = {
    all: 0,
    productivity: 0,
    internet: 0,
    media: 0,
    system: 0,
    dev: 0,
    utilities: 0
  }

  var list = entries || []
  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    if (!entry || entry.noDisplay) continue

    var title = String(entry.name || entry.id || "").trim()
    if (!title) continue

    var desktopId = String(entry.id || "")
    var normId = normalizeDesktopId(desktopId)
    var comment = String(entry.comment || entry.genericName || "").trim()
    var genericName = String(entry.genericName || "").trim()
    var keywordsText = joinArray(entry.keywords).replace(/;/g, ", ").trim()
    var categoriesText = joinArray(entry.categories).replace(/;/g, ", ").trim()
    var appCat = classifyCategory(entry)
    var execText = String(entry.execString || "").trim()

    var titleWords = wordList(title + " " + genericName)
    var acronym = ""
    for (var w = 0; w < titleWords.length; w++) acronym += titleWords[w].charAt(0)

    var item = {
      title: title,
      titleLower: title.toLowerCase(),
      subtitle: genericName || comment,
      comment: comment,
      commentLower: (comment + " " + genericName).toLowerCase(),
      desktopId: desktopId,
      normalizedId: normId,
      idLower: normId.toLowerCase(),
      keywordsText: keywordsText,
      keywordsLower: keywordsText.toLowerCase(),
      categoriesText: categoriesText,
      categoriesLower: (categoriesText + " " + appCat).toLowerCase(),
      searchText: (title + " " + genericName + " " + comment + " " + keywordsText + " " + categoriesText + " " + appCat + " " + normId).toLowerCase(),
      acronym: acronym,
      categoryId: appCat,
      categoryGlyph: fallbackGlyph(appCat),
      execText: execText,
      runInTerminal: entry.runInTerminal === true,
      isPinned: pinnedSet[normId.toLowerCase()] === true,
      iconPath: "",
      score: 100
    }

    var score = scoreMatch(item, q)
    if (score < 0) continue

    counts.all += 1
    if (counts[appCat] !== undefined) counts[appCat] += 1

    if (cat !== "all" && appCat !== cat) continue

    item.score = score
    if (typeof iconResolver === "function") {
      item.iconPath = iconResolver(entry.icon, desktopId) || ""
    }
    hits.push(item)
  }

  hits.sort(function(a, b) {
    if (q && b.score !== a.score) return b.score - a.score
    return a.title.localeCompare(b.title)
  })

  return {
    items: hits,
    counts: counts
  }
}

// Responsive grid geometry matching WacOS 7x5 on desktop and 1280x720 logical laptop screens.
function computeGridMetrics(availW, availH) {
  var w = Number(availW) || 1280
  var h = Number(availH) || 560

  var cols = 7
  var rows = 5
  if (w < 640) cols = 4
  else if (w < 860) cols = 5
  else if (w < 1040) cols = 6

  if (h < 390) rows = 3
  else if (h < 480) rows = 4

  var spacing = 6
  var cellW = Math.floor((w - (cols - 1) * spacing) / cols)
  var cellH = Math.floor((h - (rows - 1) * spacing) / rows)
  // Reserve ~54px inside each cell for margins, spacing, and up to 2 lines of label text.
  var iconSize = Math.round(Math.max(40, Math.min(68, Math.min(cellW * 0.44, cellH - 52))))

  return {
    columns: cols,
    rows: rows,
    pageSize: cols * rows,
    cellWidth: Math.min(188, Math.max(96, cellW)),
    cellHeight: Math.min(142, Math.max(90, cellH)),
    iconSize: iconSize
  }
}
