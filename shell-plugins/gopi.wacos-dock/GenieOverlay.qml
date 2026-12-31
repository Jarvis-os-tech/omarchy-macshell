import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Faithful port of WacOS_2.0/rust-teste/shell/src/genio.rs + anim.rs::bezier
// using 40 GPU-accelerated Image strips (sourceClipRect) over a fast grim capture
// of the real window, with a frosted-glass fallback when no snapshot exists.
PanelWindow {
  id: genieWin

  property var dock: null
  property bool active: false
  property string mode: "minimize" // "minimize" | "restore"
  property real progress: 0.0

  // Source window rectangle (screen-local coordinates)
  property real srcX: 80
  property real srcY: 80
  property real srcW: 900
  property real srcH: 540

  // Target dock slot rectangle (screen-local coordinates)
  property real slotLeft: 620
  property real slotRight: 660
  property real slotTop: 668
  property real slotBottom: 708

  property string iconUrl: ""
  property string snapshotUrl: ""
  property int snapshotVersion: 0

  readonly property int sliceCount: 40
  readonly property bool hasSnapshot: snapshotUrl.length > 0 && snapshotLoader.status === Image.Ready
  readonly property real imgW: snapshotLoader.implicitWidth > 0 ? snapshotLoader.implicitWidth : srcW
  readonly property real imgH: snapshotLoader.implicitHeight > 0 ? snapshotLoader.implicitHeight : srcH

  readonly property bool isLight: Util.luminance(Commons.Color.background) > 0.45
  readonly property color glassTint: isLight
    ? Qt.rgba(0.95, 0.96, 0.99, 0.80)
    : Qt.rgba(0.14, 0.17, 0.25, 0.82)
  readonly property color glassRim: isLight
    ? Qt.rgba(1, 1, 1, 0.70)
    : Qt.rgba(1, 1, 1, 0.28)

  visible: active
  color: "transparent"
  WlrLayershell.namespace: "wacos-genie"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore
  exclusiveZone: 0

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  // Click-through overlay: never steals focus or blocks clicks.
  mask: Region {}

  // Hidden probe image to know exact decoded snapshot pixel dimensions.
  Image {
    id: snapshotLoader
    visible: false
    cache: false
    asynchronous: false
    source: genieWin.snapshotUrl
  }

  // --- Exact math from WacOS_2.0/rust-teste/shell/src/genio.rs & anim.rs ---
  function clamp01(x) {
    return x < 0.0 ? 0.0 : (x > 1.0 ? 1.0 : x)
  }

  function smooth(e0, e1, x) {
    var t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)
  }

  // anim.rs::bezier(t, x1, y1, x2, y2) — 6-iteration Newton-Raphson solver
  function cubicBezier(t, x1, y1, x2, y2) {
    if (t <= 0.0) return 0.0
    if (t >= 1.0) return 1.0
    var u = t
    for (var i = 0; i < 6; i++) {
      var v = 1.0 - u
      var bx = 3.0 * v * v * u * x1 + 3.0 * v * u * u * x2 + u * u * u
      var dx = 3.0 * v * v * x1 + 6.0 * v * u * (x2 - x1) + 3.0 * u * u * (1.0 - x2)
      var e = bx - t
      if (Math.abs(e) < 1e-4 || Math.abs(dx) < 1e-6) break
      u -= e / dx
      if (u < 0.0) u = 0.0
      else if (u > 1.0) u = 1.0
    }
    var rv = 1.0 - u
    return 3.0 * rv * rv * u * y1 + 3.0 * rv * u * u * y2 + u * u * u
  }

  // genio.rs::genie_fade(p)
  function genieFade(p) {
    return 1.0 - smooth(0.88, 1.0, p)
  }

  // genio.rs::genie_scurve(u) — deep sinusoidal bottleneck (pow 1.22)
  function genieScurve(u) {
    var us = Math.pow(clamp01(u), 1.22)
    return 0.5 - 0.5 * Math.cos(Math.PI * us)
  }

  // genio.rs::strip_at(p, v0, v1) -> { left, right, top, bottom }
  function stripY(p, v) {
    var start = 0.34 * (1.0 - v) + 0.06 * v
    var end = 1.00 * (1.0 - v) + 0.80 * v
    var u = clamp01((p - start) / (end - start))
    var k = cubicBezier(u, 0.32, 0.0, 0.22, 1.0)
    var y0 = genieWin.srcY + v * genieWin.srcH
    var y1 = genieWin.slotTop + v * (genieWin.slotBottom - genieWin.slotTop)
    return y0 + (y1 - y0) * k
  }

  function stripLeft(p, ya, yb) {
    var fT = clamp01(p / 0.42)
    var funnel = 0.5 - 0.5 * Math.cos(Math.PI * fT)
    var ym = (ya + yb) * 0.5
    var yTop = genieWin.srcY
    var yBot = Math.max(genieWin.slotTop, yTop + 40.0)
    var uY = clamp01((ym - yTop) / (yBot - yTop))
    var k = genieScurve(uY) * funnel
    return genieWin.srcX + (genieWin.slotLeft - genieWin.srcX) * k
  }

  function stripRight(p, ya, yb) {
    var fT = clamp01(p / 0.42)
    var funnel = 0.5 - 0.5 * Math.cos(Math.PI * fT)
    var ym = (ya + yb) * 0.5
    var yTop = genieWin.srcY
    var yBot = Math.max(genieWin.slotTop, yTop + 40.0)
    var uY = clamp01((ym - yTop) / (yBot - yTop))
    var k = genieScurve(uY) * funnel
    return (genieWin.srcX + genieWin.srcW) + (genieWin.slotRight - (genieWin.srcX + genieWin.srcW)) * k
  }

  signal finished(string finishedMode)

  function play(animMode, sx, sy, sw, sh, dx, dy, icon, snapUrl) {
    if (sw <= 10 || sh <= 10) return
    genieAnim.stop()
    genieWin.mode = animMode === "restore" ? "restore" : "minimize"
    genieWin.srcX = sx
    genieWin.srcY = sy
    genieWin.srcW = sw
    genieWin.srcH = sh
    genieWin.slotLeft = dx - 22
    genieWin.slotRight = dx + 22
    genieWin.slotTop = dy - 22
    genieWin.slotBottom = dy + 22
    genieWin.iconUrl = icon || ""
    genieWin.snapshotUrl = ""
    if (snapUrl && snapUrl.length > 0) {
      genieWin.snapshotVersion += 1
      genieWin.snapshotUrl = snapUrl
    }
    var dur = Style.duration(520) // genio.rs::DURATION = 0.52s
    if (dur <= 0) {
      genieWin.active = false
      genieWin.finished(genieWin.mode)
      return
    }
    genieWin.progress = genieWin.mode === "restore" ? 1.0 : 0.0
    genieWin.active = true
    genieAnim.from = genieWin.mode === "restore" ? 1.0 : 0.0
    genieAnim.to = genieWin.mode === "restore" ? 0.0 : 1.0
    genieAnim.duration = dur
    genieAnim.start()
  }

  NumberAnimation {
    id: genieAnim
    target: genieWin
    property: "progress"
    duration: 520
    easing.type: Easing.Linear // genio.rs applies its own per-strip bezier curves
    onStopped: {
      genieWin.active = false
      genieWin.snapshotUrl = ""
      genieWin.finished(genieWin.mode)
    }
  }

  // Real-pixel (or frosted-glass fallback) horizontal funnel strips.
  Repeater {
    model: genieWin.sliceCount

    delegate: Item {
      required property int index
      readonly property real v0: index / genieWin.sliceCount
      readonly property real v1: (index + 1) / genieWin.sliceCount
      readonly property real ya: genieWin.stripY(genieWin.progress, v0)
      readonly property real yb: genieWin.stripY(genieWin.progress, v1)
      readonly property real sl: genieWin.stripLeft(genieWin.progress, ya, yb)
      readonly property real sr: genieWin.stripRight(genieWin.progress, ya, yb)

      x: sl
      y: ya
      width: Math.max(1, sr - sl)
      // Overlap by 1 px below so strips never show seams (genio.rs:298).
      height: Math.max(1.5, (yb - ya) + 1.0)
      opacity: genieWin.genieFade(genieWin.progress)

      Image {
        anchors.fill: parent
        visible: genieWin.hasSnapshot
        cache: false
        source: genieWin.snapshotUrl
        sourceClipRect: Qt.rect(
          0,
          Math.floor(v0 * genieWin.imgH),
          Math.max(1, Math.ceil(genieWin.imgW)),
          Math.max(1, Math.ceil((v1 - v0) * genieWin.imgH) + 1)
        )
        fillMode: Image.Stretch
        smooth: true
      }

      Rectangle {
        anchors.fill: parent
        visible: !genieWin.hasSnapshot
        color: genieWin.glassTint
        border.width: (index === 0 || index === genieWin.sliceCount - 1) ? 1 : 0
        border.color: genieWin.glassRim

        Rectangle {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: 1
          color: Util.alpha(Commons.Color.accent, 0.35)
        }
        Rectangle {
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: 1
          color: Util.alpha(Commons.Color.accent, 0.35)
        }
      }
    }
  }

  // Fallback app icon only when no window snapshot is available.
  Image {
    visible: !genieWin.hasSnapshot && genieWin.iconUrl.length > 0
    source: genieWin.iconUrl
    width: 44 + (1.0 - genieWin.progress) * 28
    height: width
    x: ((genieWin.srcX + genieWin.srcW / 2) + ((genieWin.slotLeft + genieWin.slotRight) / 2 - (genieWin.srcX + genieWin.srcW / 2)) * genieWin.genieScurve(genieWin.progress)) - width / 2
    y: ((genieWin.srcY + genieWin.srcH / 2) + ((genieWin.slotTop + genieWin.slotBottom) / 2 - (genieWin.srcY + genieWin.srcH / 2)) * genieWin.genieScurve(genieWin.progress)) - height / 2
    smooth: true
    mipmap: true
    opacity: genieWin.genieFade(genieWin.progress)
  }
}
