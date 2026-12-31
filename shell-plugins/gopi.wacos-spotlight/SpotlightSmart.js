.pragma library

// Pure-JS smart search scorer, safe recursive-descent math evaluator,
// offline unit/base/color converter, and direct URL validator.
// Ported from WacOS spotlight_smart.rs. NEVER uses eval() or new Function().

var CALC_MAX_DEPTH = 64

var FOLD_MAP = {
  "á": "a", "à": "a", "â": "a", "ã": "a", "ä": "a", "å": "a",
  "é": "e", "è": "e", "ê": "e", "ë": "e",
  "í": "i", "ì": "i", "î": "i", "ï": "i",
  "ó": "o", "ò": "o", "ô": "o", "õ": "o", "ö": "o",
  "ú": "u", "ù": "u", "û": "u", "ü": "u",
  "ç": "c", "ñ": "n"
}

function foldChar(c) {
  return FOLD_MAP[c] || c
}

function fold(s) {
  var low = String(s || "").toLowerCase()
  var out = ""
  for (var i = 0; i < low.length; i++) {
    out += foldChar(low.charAt(i))
  }
  return out
}

function isSep(c) {
  return c === " " || c === "-" || c === "_" || c === "." || c === "/" || c === "\\"
}

function isAlnum(c) {
  return (c >= "a" && c <= "z") || (c >= "0" && c <= "9")
}

function isAlpha(c) {
  return (c >= "a" && c <= "z") || (c >= "A" && c <= "Z")
}

function isDigit(c) {
  return c >= "0" && c <= "9"
}

function isHexDigit(c) {
  return isDigit(c) || (c >= "a" && c <= "f") || (c >= "A" && c <= "F")
}

function editDistanceLeOne(a, b) {
  var la = a.length
  var lb = b.length
  if (Math.abs(la - lb) > 1) return false
  var i = 0
  var j = 0
  var edits = 0
  while (i < la && j < lb) {
    if (a.charAt(i) === b.charAt(j)) {
      i++
      j++
      continue
    }
    edits++
    if (edits > 1) return false
    if (i + 1 < la && j + 1 < lb && a.charAt(i) === b.charAt(j + 1) && a.charAt(i + 1) === b.charAt(j)) {
      i += 2
      j += 2
    } else if (la > lb) {
      i++
    } else if (lb > la) {
      j++
    } else {
      i++
      j++
    }
  }
  if (i < la || j < lb) edits++
  return edits <= 1
}

function compactSubseq(hay, needle) {
  if (needle.length < 4 || needle.length > hay.length) return false
  var first = needle.charAt(0)
  for (var start = 0; start < hay.length; start++) {
    if (hay.charAt(start) !== first) continue
    var qi = 1
    var end = start
    for (var idx = start + 1; idx < hay.length; idx++) {
      if (qi < needle.length && hay.charAt(idx) === needle.charAt(qi)) {
        qi++
        end = idx
        if (qi === needle.length) break
      }
    }
    if (qi === needle.length && (end - start + 1) <= needle.length + 3) {
      return true
    }
  }
  return false
}

// Strict ranking: 130 exact, 110 prefix, 90 word/CamelCase start,
// 85 multi-token word-start, 80 acronym, 65 multi-token anywhere,
// 55 substring, 45 single-typo, 40 compact subseq.
function smartScore(name, foldedQuery) {
  var qt = String(foldedQuery || "").trim()
  if (!qt) return 100
  var raw = String(name || "")
  if (!raw) return 0

  var nc = ""
  var bounds = []
  var acronym = ""
  var prevIsSep = true
  var prevIsLower = false

  for (var i = 0; i < raw.length; i++) {
    var ch = raw.charAt(i)
    var isUpper = ch >= "A" && ch <= "Z"
    var isLower = ch >= "a" && ch <= "z"
    var fc = foldChar(ch.toLowerCase())
    var bound = prevIsSep || (prevIsLower && isUpper && isAlnum(fc))
    var activeBound = bound && isAlnum(fc)
    nc += fc
    bounds.push(activeBound)
    if (activeBound) acronym += fc
    prevIsSep = isSep(fc)
    prevIsLower = isLower
  }

  if (!nc) return 0
  if (nc === qt) return 130
  if (nc.indexOf(qt) === 0) return 110

  for (var b = 1; b < bounds.length; b++) {
    if (bounds[b] && nc.indexOf(qt, b) === b) return 90
  }

  var rawTokens = qt.split(/\s+/)
  var tokens = []
  for (var t = 0; t < rawTokens.length; t++) {
    if (rawTokens[t]) tokens.push(rawTokens[t])
  }
  if (tokens.length >= 2) {
    var allMatch = true
    var allWordStarts = true
    for (var ti = 0; ti < tokens.length; ti++) {
      var tok = tokens[ti]
      var ws = false
      for (var bi = 0; bi < bounds.length; bi++) {
        if (bounds[bi] && nc.indexOf(tok, bi) === bi) {
          ws = true
          break
        }
      }
      if (ws) continue
      allWordStarts = false
      if (nc.indexOf(tok) < 0) {
        allMatch = false
        break
      }
    }
    if (allMatch) return allWordStarts ? 85 : 65
    return 0
  }

  if (qt.length >= 2 && acronym.indexOf(qt) === 0) return 80
  if (nc.indexOf(qt) >= 0) return 55

  if (qt.length >= 4) {
    if (editDistanceLeOne(nc, qt)) return 45
    var wStart = -1
    for (var wi = 0; wi < nc.length; wi++) {
      var wc = nc.charAt(wi)
      if (isAlnum(wc) && !bounds[wi]) continue
      if (wStart >= 0) {
        var word = nc.slice(wStart, wi)
        if (word.length >= 4 && editDistanceLeOne(word, qt)) return 45
        wStart = -1
      }
      if (isAlnum(wc)) wStart = wi
    }
    if (wStart >= 0) {
      var lastWord = nc.slice(wStart)
      if (lastWord.length >= 4 && editDistanceLeOne(lastWord, qt)) return 45
    }
    if (compactSubseq(nc, qt)) return 40
  }
  return 0
}

function formatNumber(v) {
  if (typeof v !== "number" || !isFinite(v)) return null
  var clean = Math.abs(v) < 1e-12 ? 0 : v
  var out
  if (Math.abs(clean) >= 1e10) {
    out = clean.toExponential(6).replace(/(\.\d*?[1-9])0+e/, "$1e").replace(/\.0+e/, "e")
  } else {
    out = clean.toFixed(10)
    if (out.indexOf(".") >= 0) {
      out = out.replace(/0+$/, "").replace(/\.$/, "")
    }
  }
  if (out === "-0") out = "0"
  return out
}

function parseStrictNumber(s) {
  var norm = String(s || "").trim().replace(",", ".")
  if (!/^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(norm)) return null
  var v = Number(norm)
  return isFinite(v) ? v : null
}

// ---- Recursive-descent math evaluator (zero eval / Function) ----
function evalMath(rawQuery) {
  var trimmed = String(rawQuery || "").trim()
  if (!trimmed) return null

  var forced = false
  if (trimmed.charAt(0) === "=") {
    forced = true
    trimmed = trimmed.slice(1).trim()
    if (!trimmed) return null
  }

  // Natural percentage phrase: "20% of 150"
  var pctMatch = trimmed.match(/^([+-]?\d+(?:[.,]\d+)?)\s*%\s+(?:of|de)\s+([+-]?\d+(?:[.,]\d+)?)$/i)
  if (pctMatch) {
    var pct = parseStrictNumber(pctMatch[1])
    var base = parseStrictNumber(pctMatch[2])
    if (pct !== null && base !== null) {
      return formatNumber(base * (pct / 100))
    }
  }

  var state = {
    s: trimmed,
    i: 0,
    ok: true,
    hadOpOrFn: false,
    depth: 0
  }

  function peek() {
    return state.i < state.s.length ? state.s.charAt(state.i) : ""
  }

  function skipWs() {
    while (state.i < state.s.length && /\s/.test(state.s.charAt(state.i))) {
      state.i++
    }
  }

  function readIdent() {
    var start = state.i
    while (state.i < state.s.length) {
      var ch = state.s.charAt(state.i)
      if (isAlpha(ch) || isDigit(ch) || ch === "_") state.i++
      else break
    }
    return state.s.slice(start, state.i).toLowerCase()
  }

  function enter() {
    if (state.depth >= CALC_MAX_DEPTH) {
      state.ok = false
      state.i = state.s.length
      return false
    }
    state.depth++
    return true
  }

  function parsePrimary() {
    if (!enter()) return 0
    var v = parsePrimaryInner()
    state.depth--
    return v
  }

  function parsePrimaryInner() {
    skipWs()
    var ch = peek()
    if (ch === "(") {
      state.i++
      var inner = parseExpr()
      skipWs()
      if (peek() === ")") state.i++
      else state.ok = false
      return inner
    }
    if (ch === "-") {
      state.i++
      state.hadOpOrFn = true
      return -parsePrimary()
    }
    if (ch === "+") {
      state.i++
      state.hadOpOrFn = true
      return parsePrimary()
    }
    if (isAlpha(ch)) {
      var name = readIdent()
      skipWs()
      if (peek() === "(") {
        state.i++
        var arg = parseExpr()
        skipWs()
        if (peek() === ")") state.i++
        else state.ok = false
        state.hadOpOrFn = true
        if (name === "sqrt") {
          if (arg < 0) { state.ok = false; return 0 }
          return Math.sqrt(arg)
        }
        if (name === "abs") return Math.abs(arg)
        if (name === "sin") return Math.sin(arg)
        if (name === "cos") return Math.cos(arg)
        if (name === "tan") return Math.tan(arg)
        if (name === "log" || name === "log10") {
          if (arg <= 0) { state.ok = false; return 0 }
          return Math.log(arg) / Math.LN10
        }
        if (name === "ln") {
          if (arg <= 0) { state.ok = false; return 0 }
          return Math.log(arg)
        }
        if (name === "round") return Math.round(arg)
        if (name === "floor") return Math.floor(arg)
        if (name === "ceil") return Math.ceil(arg)
        state.ok = false
        return 0
      }
      state.hadOpOrFn = true
      if (name === "pi") return Math.PI
      if (name === "e") return Math.E
      state.ok = false
      return 0
    }

    var start = state.i
    var hasDot = false
    while (state.i < state.s.length) {
      var d = state.s.charAt(state.i)
      if (isDigit(d)) {
        state.i++
      } else if ((d === "." || d === ",") && !hasDot) {
        hasDot = true
        state.i++
      } else {
        break
      }
    }
    if (state.i === start) {
      state.ok = false
      return 0
    }
    var numStr = state.s.slice(start, state.i).replace(",", ".")
    var val = Number(numStr)
    if (!isFinite(val)) {
      state.ok = false
      return 0
    }
    skipWs()
    if (peek() === "%") {
      // Disambiguate postfix percent ("50%", "50% * 2", "150 + 15%")
      // from binary modulo ("10 % 3", "10 % (3)").
      var afterPct = state.i + 1
      while (afterPct < state.s.length && /\s/.test(state.s.charAt(afterPct))) afterPct++
      var nextAfterPct = afterPct < state.s.length ? state.s.charAt(afterPct) : ""
      var looksLikeModulo = nextAfterPct !== "" && (isDigit(nextAfterPct) || nextAfterPct === "." || nextAfterPct === "(" || isAlpha(nextAfterPct))
      if (!looksLikeModulo) {
        state.i++
        state.hadOpOrFn = true
        val = val / 100
      }
    }
    return val
  }

  function parsePow() {
    if (!enter()) return 0
    var base = parsePrimary()
    skipWs()
    if (peek() === "^") {
      state.i++
      state.hadOpOrFn = true
      var exp = parsePow()
      base = Math.pow(base, exp)
    }
    state.depth--
    return base
  }

  function parseTerm() {
    var v = parsePow()
    while (state.ok) {
      skipWs()
      var ch = peek()
      if (ch === "*" || ch === "×" || ch === "x") {
        if (ch === "x") {
          var next = state.i + 1 < state.s.length ? state.s.charAt(state.i + 1) : ""
          if (isAlpha(next)) return v
        }
        state.i++
        state.hadOpOrFn = true
        v *= parsePow()
      } else if (ch === "/" || ch === "÷") {
        state.i++
        state.hadOpOrFn = true
        var divisor = parsePow()
        if (divisor === 0) {
          state.ok = false
          return 0
        }
        v /= divisor
      } else if (ch === "%") {
        state.i++
        state.hadOpOrFn = true
        var modDiv = parsePow()
        if (modDiv === 0) {
          state.ok = false
          return 0
        }
        v = v % modDiv
      } else {
        return v
      }
    }
    return v
  }

  function parsePercentOrTerm(base) {
    var saveI = state.i
    var saveOk = state.ok
    skipWs()
    var k = state.i
    var hasDot = false
    while (k < state.s.length) {
      var c = state.s.charAt(k)
      if (isDigit(c)) k++
      else if ((c === "." || c === ",") && !hasDot) { hasDot = true; k++ }
      else break
    }
    if (k > state.i && k < state.s.length && state.s.charAt(k) === "%") {
      var after = k + 1
      while (after < state.s.length && /\s/.test(state.s.charAt(after))) after++
      if (after === state.s.length || state.s.charAt(after) === ")" || state.s.charAt(after) === "+" || state.s.charAt(after) === "-") {
        var pct = Number(state.s.slice(state.i, k).replace(",", "."))
        if (isFinite(pct)) {
          state.i = k + 1
          return base * (pct / 100)
        }
      }
    }
    state.i = saveI
    state.ok = saveOk
    return parseTerm()
  }

  function parseExpr() {
    var v = parseTerm()
    while (state.ok) {
      skipWs()
      var ch = peek()
      if (ch === "+") {
        state.i++
        state.hadOpOrFn = true
        v += parsePercentOrTerm(v)
      } else if (ch === "-") {
        state.i++
        state.hadOpOrFn = true
        v -= parsePercentOrTerm(v)
      } else {
        return v
      }
    }
    return v
  }

  var result = parseExpr()
  skipWs()
  if (!state.ok || state.i < state.s.length) return null
  if (!forced && !state.hadOpOrFn) return null
  return formatNumber(result)
}

// ---- Offline unit conversions ----
var UNITS = {
  // Length -> meters
  "mm": { f: "len", k: 0.001, label: "mm" },
  "millimeter": { f: "len", k: 0.001, label: "mm" },
  "millimeters": { f: "len", k: 0.001, label: "mm" },
  "cm": { f: "len", k: 0.01, label: "cm" },
  "centimeter": { f: "len", k: 0.01, label: "cm" },
  "centimeters": { f: "len", k: 0.01, label: "cm" },
  "m": { f: "len", k: 1.0, label: "m" },
  "meter": { f: "len", k: 1.0, label: "m" },
  "meters": { f: "len", k: 1.0, label: "m" },
  "km": { f: "len", k: 1000.0, label: "km" },
  "kilometer": { f: "len", k: 1000.0, label: "km" },
  "kilometers": { f: "len", k: 1000.0, label: "km" },
  "in": { f: "len", k: 0.0254, label: "in" },
  "inch": { f: "len", k: 0.0254, label: "in" },
  "inches": { f: "len", k: 0.0254, label: "in" },
  "ft": { f: "len", k: 0.3048, label: "ft" },
  "foot": { f: "len", k: 0.3048, label: "ft" },
  "feet": { f: "len", k: 0.3048, label: "ft" },
  "yd": { f: "len", k: 0.9144, label: "yd" },
  "yard": { f: "len", k: 0.9144, label: "yd" },
  "yards": { f: "len", k: 0.9144, label: "yd" },
  "mi": { f: "len", k: 1609.344, label: "mi" },
  "mile": { f: "len", k: 1609.344, label: "mi" },
  "miles": { f: "len", k: 1609.344, label: "mi" },
  // Mass -> grams
  "mg": { f: "mass", k: 0.001, label: "mg" },
  "g": { f: "mass", k: 1.0, label: "g" },
  "gram": { f: "mass", k: 1.0, label: "g" },
  "grams": { f: "mass", k: 1.0, label: "g" },
  "kg": { f: "mass", k: 1000.0, label: "kg" },
  "kilogram": { f: "mass", k: 1000.0, label: "kg" },
  "kilograms": { f: "mass", k: 1000.0, label: "kg" },
  "oz": { f: "mass", k: 28.349523125, label: "oz" },
  "ounce": { f: "mass", k: 28.349523125, label: "oz" },
  "ounces": { f: "mass", k: 28.349523125, label: "oz" },
  "lb": { f: "mass", k: 453.59237, label: "lb" },
  "lbs": { f: "mass", k: 453.59237, label: "lb" },
  "pound": { f: "mass", k: 453.59237, label: "lb" },
  "pounds": { f: "mass", k: 453.59237, label: "lb" },
  // Temperature
  "c": { f: "temp", k: 0, label: "°C" },
  "°c": { f: "temp", k: 0, label: "°C" },
  "celsius": { f: "temp", k: 0, label: "°C" },
  "f": { f: "temp", k: 1, label: "°F" },
  "°f": { f: "temp", k: 1, label: "°F" },
  "fahrenheit": { f: "temp", k: 1, label: "°F" },
  "k": { f: "temp", k: 2, label: "K" },
  "kelvin": { f: "temp", k: 2, label: "K" },
  // Data -> bytes (SI & IEC)
  "b": { f: "data", k: 1, label: "B" },
  "byte": { f: "data", k: 1, label: "B" },
  "bytes": { f: "data", k: 1, label: "B" },
  "kb": { f: "data", k: 1000, label: "KB" },
  "mb": { f: "data", k: 1000000, label: "MB" },
  "gb": { f: "data", k: 1000000000, label: "GB" },
  "tb": { f: "data", k: 1000000000000, label: "TB" },
  "kib": { f: "data", k: 1024, label: "KiB" },
  "mib": { f: "data", k: 1048576, label: "MiB" },
  "gib": { f: "data", k: 1073741824, label: "GiB" },
  "tib": { f: "data", k: 1099511627776, label: "TiB" },
  // Time -> seconds
  "ms": { f: "time", k: 0.001, label: "ms" },
  "s": { f: "time", k: 1, label: "s" },
  "sec": { f: "time", k: 1, label: "s" },
  "secs": { f: "time", k: 1, label: "s" },
  "min": { f: "time", k: 60, label: "min" },
  "mins": { f: "time", k: 60, label: "min" },
  "minute": { f: "time", k: 60, label: "min" },
  "minutes": { f: "time", k: 60, label: "min" },
  "h": { f: "time", k: 3600, label: "h" },
  "hr": { f: "time", k: 3600, label: "h" },
  "hrs": { f: "time", k: 3600, label: "h" },
  "hour": { f: "time", k: 3600, label: "h" },
  "hours": { f: "time", k: 3600, label: "h" },
  "d": { f: "time", k: 86400, label: "d" },
  "day": { f: "time", k: 86400, label: "d" },
  "days": { f: "time", k: 86400, label: "d" },
  "w": { f: "time", k: 604800, label: "w" },
  "wk": { f: "time", k: 604800, label: "w" },
  "week": { f: "time", k: 604800, label: "w" },
  "weeks": { f: "time", k: 604800, label: "w" },
  // Speed -> m/s
  "m/s": { f: "speed", k: 1, label: "m/s" },
  "mps": { f: "speed", k: 1, label: "m/s" },
  "km/h": { f: "speed", k: 1 / 3.6, label: "km/h" },
  "kmh": { f: "speed", k: 1 / 3.6, label: "km/h" },
  "kph": { f: "speed", k: 1 / 3.6, label: "km/h" },
  "mph": { f: "speed", k: 0.44704, label: "mph" },
  // Volume -> ml
  "ml": { f: "vol", k: 1, label: "ml" },
  "l": { f: "vol", k: 1000, label: "L" },
  "liter": { f: "vol", k: 1000, label: "L" },
  "liters": { f: "vol", k: 1000, label: "L" },
  "floz": { f: "vol", k: 29.5735295625, label: "fl oz" },
  "cup": { f: "vol", k: 236.5882365, label: "cups" },
  "cups": { f: "vol", k: 236.5882365, label: "cups" },
  "gal": { f: "vol", k: 3785.411784, label: "gal" },
  "gallon": { f: "vol", k: 3785.411784, label: "gal" },
  "gallons": { f: "vol", k: 3785.411784, label: "gal" }
}

function evalUnit(rawQuery) {
  var q = String(rawQuery || "").trim()
  if (q.charAt(0) === "=") q = q.slice(1).trim()
  var m = q.match(/^([+-]?\d+(?:[.,]\d+)?)\s*([a-zA-Z°/]+)\s+(?:to|in|->)\s+([a-zA-Z°/]+)$/i)
  if (!m) return null
  var val = parseStrictNumber(m[1])
  if (val === null) return null
  var from = UNITS[m[2].toLowerCase()]
  var to = UNITS[m[3].toLowerCase()]
  if (!from || !to || from.f !== to.f) return null

  var out
  if (from.f === "temp") {
    var c = from.label === "°C" ? val : (from.label === "°F" ? (val - 32) * 5 / 9 : val - 273.15)
    out = to.label === "°C" ? c : (to.label === "°F" ? c * 9 / 5 + 32 : c + 273.15)
  } else {
    out = val * from.k / to.k
  }
  var numStr = formatNumber(out)
  if (numStr === null) return null
  var display = numStr + " " + to.label
  return {
    kind: "convert",
    display: display,
    value: display,
    detail: q
  }
}

// ---- Number base conversion (hex / bin / dec) ----
function evalBase(rawQuery) {
  var t = String(rawQuery || "").trim()
  var low = t.toLowerCase()
  var lhs = ""
  var target = ""
  var sepMatch = low.match(/^(.+?)\s+(?:to|in|->)\s+([a-z0-9]+)$/)
  if (sepMatch) {
    lhs = sepMatch[1].trim()
    target = sepMatch[2].trim()
  } else if (low.indexOf("0x") === 0 || low.indexOf("0b") === 0) {
    lhs = low
    target = "dec"
  } else {
    return null
  }

  var val = NaN
  if (lhs.indexOf("0x") === 0 && /^0x[0-9a-f]+$/.test(lhs)) {
    val = parseInt(lhs.slice(2), 16)
  } else if (lhs.indexOf("0b") === 0 && /^0b[01]+$/.test(lhs)) {
    val = parseInt(lhs.slice(2), 2)
  } else if (/^\d+$/.test(lhs)) {
    val = parseInt(lhs, 10)
  } else {
    return null
  }
  if (!isFinite(val) || val < 0 || val > 9007199254740991) return null

  var out = ""
  if (target === "dec" || target === "decimal" || target === "10") out = String(val)
  else if (target === "hex" || target === "hexadecimal" || target === "16") out = "0x" + val.toString(16).toUpperCase()
  else if (target === "bin" || target === "binary" || target === "2") out = "0b" + val.toString(2)
  else return null

  return {
    kind: "base",
    display: out,
    value: out,
    detail: t
  }
}

// ---- Hex color conversion ----
function evalColor(rawQuery) {
  var t = String(rawQuery || "").trim()
  if (t.charAt(0) !== "#") return null
  var hex = t.slice(1)
  var r = 0, g = 0, b = 0
  if (hex.length === 3 && /^[0-9a-fA-F]{3}$/.test(hex)) {
    r = parseInt(hex.charAt(0) + hex.charAt(0), 16)
    g = parseInt(hex.charAt(1) + hex.charAt(1), 16)
    b = parseInt(hex.charAt(2) + hex.charAt(2), 16)
  } else if (hex.length === 6 && /^[0-9a-fA-F]{6}$/.test(hex)) {
    r = parseInt(hex.slice(0, 2), 16)
    g = parseInt(hex.slice(2, 4), 16)
    b = parseInt(hex.slice(4, 6), 16)
  } else {
    return null
  }
  var rf = r / 255, gf = g / 255, bf = b / 255
  var max = Math.max(rf, gf, bf)
  var min = Math.min(rf, gf, bf)
  var l = (max + min) / 2
  var h = 0, s = 0
  if (Math.abs(max - min) >= 1e-9) {
    var d = max - min
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
    if (Math.abs(max - rf) < 1e-9) h = (gf - bf) / d + (gf < bf ? 6 : 0)
    else if (Math.abs(max - gf) < 1e-9) h = (bf - rf) / d + 2
    else h = (rf - gf) / d + 4
    h /= 6
  }
  var rgb = "rgb(" + r + ", " + g + ", " + b + ")"
  var hsl = "hsl(" + Math.round(h * 360) + "°, " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)"
  var swatch = "#" + ((1 << 24) + (r << 16) + (g << 8) + b).toString(16).slice(1).toUpperCase()
  return {
    kind: "color",
    display: rgb,
    value: rgb,
    detail: swatch + " · " + hsl,
    swatchHex: swatch
  }
}

// ---- Direct URL detection ----
var KNOWN_TLDS = {
  "com": true, "org": true, "net": true, "io": true, "dev": true, "ai": true,
  "app": true, "rs": true, "ca": true, "br": true, "uk": true, "de": true,
  "gov": true, "edu": true, "me": true, "co": true, "gg": true, "tv": true,
  "sh": true, "xyz": true, "in": true
}

function evalUrl(rawQuery) {
  var t = String(rawQuery || "").trim()
  if (!t || /\s/.test(t) || t.indexOf("\\") >= 0) return null
  var low = t.toLowerCase()
  if (low.indexOf("http://") === 0 || low.indexOf("https://") === 0) {
    var rest = t.split("://")[1] || ""
    if (!rest) return null
    return {
      kind: "url",
      display: t,
      value: t,
      detail: ""
    }
  }
  if (low.indexOf("localhost:") === 0) {
    var portMatch = low.slice(10).match(/^\d+/)
    if (portMatch) {
      return {
        kind: "url",
        display: t,
        value: "http://" + t,
        detail: ""
      }
    }
  }
  var slashIdx = t.indexOf("/")
  var host = slashIdx >= 0 ? t.slice(0, slashIdx) : t
  var hostNoPort = host.split(":")[0]
  var dotIdx = hostNoPort.lastIndexOf(".")
  if (dotIdx <= 0) return null
  var tld = hostNoPort.slice(dotIdx + 1).toLowerCase()
  if (hostNoPort.length > 3 && KNOWN_TLDS[tld] && /^[a-zA-Z0-9.-]+$/.test(hostNoPort)) {
    return {
      kind: "url",
      display: t,
      value: "https://" + t,
      detail: ""
    }
  }
  return null
}

function instantAnswer(rawQuery) {
  var q = String(rawQuery || "").trim()
  if (!q) return null
  var col = evalColor(q)
  if (col) return col
  var base = evalBase(q)
  if (base) return base
  var unit = evalUnit(q)
  if (unit) return unit
  var url = evalUrl(q)
  if (url) return url
  var math = evalMath(q)
  if (math !== null) {
    var expr = q.charAt(0) === "=" ? q.slice(1).trim() : q
    return {
      kind: "calc",
      display: math,
      value: math,
      detail: expr
    }
  }
  return null
}

function webSearchUrl(rawQuery) {
  var q = String(rawQuery || "").trim()
  return "https://duckduckgo.com/?q=" + encodeURIComponent(q)
}
