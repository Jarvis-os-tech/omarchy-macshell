import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "WidgetsModel.js" as Model

Item {
  id: widget

  property var themeRoot: null
  property var strings: null
  property var metrics: ({ artSize: 48 })
  property var activePlayer: null

  signal previousRequested()
  signal playPauseRequested()
  signal nextRequested()

  readonly property bool isDark: themeRoot ? themeRoot.isDarkSurface : true
  readonly property color inkPrimary: themeRoot ? themeRoot.inkPrimary : Commons.Color.foreground
  readonly property color inkSecondary: themeRoot ? themeRoot.inkSecondary : Util.alpha(Commons.Color.foreground, 0.70)
  readonly property color accentColor: themeRoot ? themeRoot.accentColor : Commons.Color.accent

  readonly property bool hasPlayer: activePlayer !== null && activePlayer !== undefined
  readonly property bool isPlaying: hasPlayer && !!activePlayer.isPlaying
  readonly property string titleText: {
    if (!hasPlayer) return strings ? strings.t("media.idle") : "Nothing playing"
    var t = String(activePlayer.trackTitle || "").trim()
    return t.length > 0 ? t : (strings ? strings.t("media.unknownTitle") : "Untitled")
  }
  readonly property string artistText: {
    if (!hasPlayer) return strings ? strings.t("media.idleHint") : ""
    var a = String(activePlayer.trackArtist || "").trim()
    if (a.length > 0) return a
    var al = String(activePlayer.trackAlbum || "").trim()
    return al.length > 0 ? al : (strings ? strings.t("media.unknownArtist") : "Unknown artist")
  }
  readonly property string identityText: {
    if (!hasPlayer) return ""
    var id = String(activePlayer.identity || activePlayer.desktopEntry || "").trim()
    return id
  }
  readonly property string artUrl: {
    if (!hasPlayer) return ""
    var u = String(activePlayer.trackArtUrl || "").trim()
    return Model.isSafeImageUrl(u) ? u : ""
  }
  readonly property bool canPrev: hasPlayer && !!activePlayer.canGoPrevious
  readonly property bool canNext: hasPlayer && !!activePlayer.canGoNext
  readonly property bool canToggle: hasPlayer && !!(activePlayer.canTogglePlaying || activePlayer.canPlay || activePlayer.canPause)

  implicitHeight: mainCol.implicitHeight
  Layout.fillWidth: true

  component MediaBtn: Rectangle {
    id: mb
    property string glyph: ""
    property bool primaryBtn: false
    property bool actionEnabled: false
    signal clicked()

    width: Style.space(primaryBtn ? 30 : 24)
    height: Style.space(primaryBtn ? 30 : 24)
    radius: height / 2
    opacity: actionEnabled ? 1.0 : 0.35
    color: !actionEnabled
      ? Util.alpha(widget.inkPrimary, 0.06)
      : (primaryBtn
          ? (mbMouse.containsMouse ? Util.alpha(widget.accentColor, 0.92) : Util.alpha(widget.accentColor, 0.80))
          : (mbMouse.containsMouse ? Util.alpha(widget.accentColor, 0.28) : Util.alpha(widget.inkPrimary, widget.isDark ? 0.11 : 0.09)))
    border.width: primaryBtn ? 0 : 1
    border.color: Util.alpha(widget.inkPrimary, 0.14)

    Behavior on color {
      ColorAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic }
    }

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: mb.glyph
      color: mb.primaryBtn ? Commons.Color.background : widget.inkPrimary
      font.family: Style.font.family
      font.pixelSize: mb.primaryBtn ? Style.font.body : Style.font.caption
    }

    MouseArea {
      id: mbMouse
      anchors.fill: parent
      enabled: mb.actionEnabled
      hoverEnabled: true
      cursorShape: mb.actionEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: mb.clicked()
    }
  }

  ColumnLayout {
    id: mainCol
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: Style.space(6)

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: widget.strings ? widget.strings.t("media.title") : "Now Playing"
        color: widget.inkSecondary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: Font.Bold
        elide: Text.ElideRight
      }

      Rectangle {
        visible: widget.identityText.length > 0
        radius: height / 2
        color: Util.alpha(widget.inkPrimary, 0.10)
        implicitWidth: Math.min(Style.space(90), idTxt.implicitWidth + Style.space(10))
        implicitHeight: Style.space(16)

        Text {
          id: idTxt
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width - Style.space(8))
          textFormat: Text.PlainText
          text: widget.identityText
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(10)

      // Rounded album art container
      Rectangle {
        id: artBox
        Layout.preferredWidth: Style.space(widget.metrics.artSize || 48)
        Layout.preferredHeight: Style.space(widget.metrics.artSize || 48)
        radius: Style.space(12)
        color: Util.alpha(widget.accentColor, widget.isDark ? 0.16 : 0.12)
        border.width: 1
        border.color: Util.alpha(widget.inkPrimary, 0.14)
        clip: true

        Image {
          id: artImg
          anchors.fill: parent
          source: widget.artUrl
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          smooth: true
          cache: false
          sourceSize.width: 128
          sourceSize.height: 128
          visible: status === Image.Ready
        }

        Text {
          anchors.centerIn: parent
          visible: artImg.status !== Image.Ready
          textFormat: Text.PlainText
          text: "\u{F075A}"
          color: widget.accentColor
          font.family: Style.font.family
          font.pixelSize: Style.space(22)
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(2)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: widget.titleText
          color: widget.inkPrimary
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: widget.artistText
          color: widget.inkSecondary
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          maximumLineCount: widget.hasPlayer ? 1 : 2
          wrapMode: widget.hasPlayer ? Text.NoWrap : Text.Wrap
        }

        RowLayout {
          Layout.topMargin: Style.space(3)
          spacing: Style.space(6)
          visible: widget.hasPlayer

          MediaBtn {
            glyph: "\u{F04AE}"
            actionEnabled: widget.canPrev
            onClicked: widget.previousRequested()
          }
          MediaBtn {
            glyph: widget.isPlaying ? "\u{F03E4}" : "\u{F040A}"
            primaryBtn: true
            actionEnabled: widget.canToggle
            onClicked: widget.playPauseRequested()
          }
          MediaBtn {
            glyph: "\u{F04AD}"
            actionEnabled: widget.canNext
            onClicked: widget.nextRequested()
          }
        }
      }
    }
  }
}
