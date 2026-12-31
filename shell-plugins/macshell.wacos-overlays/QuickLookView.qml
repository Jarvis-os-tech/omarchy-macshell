import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "OverlayModel.js" as OverlayModel

Item {
  id: view

  property var strings: null
  property bool dryRun: false
  property string targetPath: ""
  property string cleanPath: ""
  property string previewKind: "meta"
  property bool loadingFile: false
  property bool fileExists: false
  property bool isDirectory: false
  property double fileSize: 0
  property string mimeType: ""
  property string textContent: ""
  property bool textTruncated: false

  signal dismissRequested()

  function t(key) {
    return strings ? strings.t(key) : key
  }

  function loadPath(rawPath) {
    var clean = OverlayModel.sanitizePath(rawPath)
    targetPath = clean
    cleanPath = clean
    previewKind = "meta"
    loadingFile = false
    fileExists = false
    isDirectory = false
    fileSize = 0
    mimeType = ""
    textContent = ""
    textTruncated = false

    if (!clean) return
    loadingFile = true
    previewKind = OverlayModel.previewKindForPath(clean)
    if (dryRun) {
      loadingFile = false
      return
    }
    if (!statProc.running) statProc.running = true
    if (!fileTypeProc.running) fileTypeProc.running = true
  }

  function openExternal() {
    if (!cleanPath || dryRun) return
    Quickshell.execDetached(["xdg-open", cleanPath])
    dismissRequested()
  }

  function revealParent() {
    if (!cleanPath || dryRun) return
    var dir = isDirectory ? cleanPath : OverlayModel.dirName(cleanPath)
    Quickshell.execDetached(["xdg-open", dir])
    dismissRequested()
  }

  function handleKey(event) {
    if (event.key === Qt.Key_Escape || event.key === Qt.Key_Space) {
      dismissRequested()
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      openExternal()
      event.accepted = true
      return
    }
  }

  Process {
    id: statProc
    command: ["stat", "-Lc", "%F|%s", "--", view.cleanPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) {
          view.fileExists = false
          view.loadingFile = false
          return
        }
        var sep = raw.indexOf("|")
        var ftype = sep >= 0 ? raw.substring(0, sep) : raw
        var sz = sep >= 0 ? Number(raw.substring(sep + 1)) : 0
        view.fileExists = true
        view.isDirectory = ftype.indexOf("directory") >= 0
        view.fileSize = isFinite(sz) ? sz : 0
        if (view.isDirectory) {
          view.previewKind = "meta"
          view.loadingFile = false
        } else if (view.previewKind === "text") {
          view.textTruncated = view.fileSize > OverlayModel.MAX_TEXT_PREVIEW_BYTES
          if (!headProc.running) headProc.running = true
        } else {
          view.loadingFile = false
        }
      }
    }
  }

  Process {
    id: fileTypeProc
    command: ["file", "-b", "--", view.cleanPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        view.mimeType = OverlayModel.truncateText(String(text || "").trim(), 120)
      }
    }
  }

  Process {
    id: headProc
    command: ["head", "-c", String(OverlayModel.MAX_TEXT_PREVIEW_BYTES), "--", view.cleanPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        view.textContent = String(text || "")
        view.loadingFile = false
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    onClicked: view.dismissRequested()
  }

  GlassCard {
    id: modal
    anchors.centerIn: parent
    width: Math.min(view.width - Style.space(64), Style.space(860))
    height: Math.min(view.height - Style.space(64), Style.space(620))
    radiusScale: 1.6
    glassOpacity: 0.88

    MouseArea { anchors.fill: parent }

    Column {
      anchors.fill: parent

      // Top Quick Look title bar
      Item {
        id: chromeBar
        width: parent.width
        height: Style.space(46)

        // Close button
        Rectangle {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(26)
          height: Style.space(26)
          radius: width / 2
          color: qlCloseMouse.containsMouse
            ? Commons.Color.urgent
            : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.14)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0156}"
            color: qlCloseMouse.containsMouse ? Commons.Color.background : Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: qlCloseMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.dismissRequested()
          }
        }

        // File title centered
        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(240)

          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: view.cleanPath ? OverlayModel.baseName(view.cleanPath) : view.t("ql.title")
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideMiddle
          }

          Text {
            width: parent.width
            visible: view.fileExists && !view.isDirectory
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: OverlayModel.formatBytes(view.fileSize)
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
          }
        }

        // Open button
        GlassCard {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          visible: view.fileExists
          width: openBtnRow.implicitWidth + Style.space(20)
          height: Style.space(28)
          radiusScale: 0.7
          glassOpacity: qlOpenMouse.containsMouse ? 0.85 : 0.56
          highlighted: qlOpenMouse.containsMouse

          Row {
            id: openBtnRow
            anchors.centerIn: parent
            spacing: Style.space(6)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "\u{F03CC}"
              color: Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: view.t("ql.open")
              color: Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }

          MouseArea {
            id: qlOpenMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.openExternal()
          }
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: 1
          color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.1)
        }
      }

      // Preview body
      Item {
        id: previewBody
        width: parent.width
        height: parent.height - chromeBar.height - footerBar.height
        clip: true

        Text {
          anchors.centerIn: parent
          visible: view.loadingFile
          textFormat: Text.PlainText
          text: view.t("ql.loading")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Text {
          anchors.centerIn: parent
          visible: !view.loadingFile && !view.fileExists
          textFormat: Text.PlainText
          text: view.cleanPath ? view.t("ql.missing") : view.t("ql.noFile")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
        }

        // Image preview
        Image {
          anchors.fill: parent
          anchors.margins: Style.space(18)
          visible: !view.loadingFile && view.fileExists && view.previewKind === "image"
          source: view.fileExists && view.previewKind === "image" ? OverlayModel.fileUrlFromPath(view.cleanPath) : ""
          fillMode: Image.PreserveAspectFit
          asynchronous: true
          cache: false
          sourceSize.width: Math.min(1600, Math.max(320, previewBody.width))
          sourceSize.height: Math.min(1200, Math.max(240, previewBody.height))
        }

        // Plain-text / code / markdown preview (Text.PlainText ONLY)
        Column {
          anchors.fill: parent
          anchors.margins: Style.space(16)
          spacing: Style.space(8)
          visible: !view.loadingFile && view.fileExists && view.previewKind === "text"

          Rectangle {
            width: parent.width
            height: Style.space(28)
            radius: Style.space(6)
            visible: view.textTruncated
            color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.16)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: view.t("ql.truncated")
              color: Commons.Color.foreground
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          Flickable {
            width: parent.width
            height: parent.height - (view.textTruncated ? Style.space(36) : 0)
            contentWidth: width
            contentHeight: codeText.implicitHeight + Style.space(12)
            clip: true

            Text {
              id: codeText
              width: parent.width
              textFormat: Text.PlainText
              text: view.textContent
              color: Commons.Color.foreground
              font.family: "monospace"
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WrapAnywhere
            }
          }
        }

        // Metadata card for directories / binary files
        Column {
          anchors.centerIn: parent
          width: Math.min(parent.width - Style.space(64), Style.space(480))
          spacing: Style.space(12)
          visible: !view.loadingFile && view.fileExists && view.previewKind === "meta"

          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Style.space(76)
            height: Style.space(76)
            radius: Style.space(18)
            color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.2)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: view.isDirectory ? "\u{F024B}" : "\u{F0214}"
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Math.round(Style.font.display * 1.4)
            }
          }

          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: OverlayModel.baseName(view.cleanPath)
            color: Commons.Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideMiddle
          }

          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: view.isDirectory ? view.t("ql.directory") : view.t("ql.binaryHint")
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          GlassCard {
            width: parent.width
            height: metaRows.implicitHeight + Style.space(24)
            radiusScale: 1.0
            glassOpacity: 0.56

            Column {
              id: metaRows
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(6)

              Text {
                width: parent.width
                visible: view.mimeType.length > 0
                textFormat: Text.PlainText
                text: view.t("ql.type") + ": " + view.mimeType
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }

              Text {
                width: parent.width
                visible: !view.isDirectory
                textFormat: Text.PlainText
                text: view.t("ql.size") + ": " + OverlayModel.formatBytes(view.fileSize)
                color: Commons.Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: view.t("ql.location") + ": " + view.cleanPath
                color: Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideMiddle
              }
            }
          }
        }
      }

      // Footer hint bar
      Item {
        id: footerBar
        width: parent.width
        height: Style.space(32)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: view.t("ql.hint")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
        }
      }
    }
  }
}
