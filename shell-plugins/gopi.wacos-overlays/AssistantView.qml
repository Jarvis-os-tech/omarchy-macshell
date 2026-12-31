import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: view

  property var strings: null
  property bool dryRun: false
  property bool hasAgentCli: false
  property bool hasVoiceCli: false
  property string queryText: ""
  property string statusMessage: ""
  property bool probedTools: false

  signal dismissRequested()

  function t(key) {
    return strings ? strings.t(key) : key
  }

  function prepareOpen() {
    statusMessage = ""
    if (!probedTools && !dryRun) {
      probedTools = true
      if (!probeProc.running) probeProc.running = true
    }
    Qt.callLater(function() { promptInput.forceActiveFocus() })
  }

  function submitQuery() {
    var q = String(queryText || "").trim()
    if (!q) {
      statusMessage = t("assistant.emptyQuery")
      return
    }
    if (dryRun) {
      statusMessage = t("assistant.handoffAgent")
      return
    }
    if (!hasAgentCli) {
      statusMessage = t("assistant.noTool")
      return
    }
    statusMessage = t("assistant.handoffAgent")
    Quickshell.execDetached(["omarchy-agent", "--prompt", q])
    queryText = ""
    dismissRequested()
  }

  function triggerVoice() {
    if (dryRun) {
      statusMessage = t("assistant.handoffVoice")
      return
    }
    if (!hasVoiceCli) {
      statusMessage = t("assistant.noVoice")
      return
    }
    statusMessage = t("assistant.handoffVoice")
    Quickshell.execDetached(["oma", "toggle"])
    dismissRequested()
  }

  function handleKey(event) {
    if (event.key === Qt.Key_Escape) {
      dismissRequested()
      event.accepted = true
    }
  }

  Process {
    id: probeProc
    command: ["sh", "-c", "command -v omarchy-agent >/dev/null 2>&1 && echo agent; command -v oma >/dev/null 2>&1 && echo voice; true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = String(text || "")
        view.hasAgentCli = out.indexOf("agent") >= 0
        view.hasVoiceCli = out.indexOf("voice") >= 0
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    onClicked: view.dismissRequested()
  }

  GlassCard {
    id: barCard
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round(view.height * 0.14)
    width: Math.min(view.width - Style.space(48), Style.space(620))
    height: barCol.implicitHeight + Style.space(26)
    radiusScale: 2.0
    glassOpacity: 0.88
    highlighted: promptInput.activeFocus

    MouseArea { anchors.fill: parent }

    Column {
      id: barCol
      anchors.fill: parent
      anchors.margins: Style.space(13)
      spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(10)

        // Apple Intelligence / Oma orb glyph
        Rectangle {
          width: Style.space(38)
          height: Style.space(38)
          radius: width / 2
          anchors.verticalCenter: parent.verticalCenter
          gradient: Gradient {
            GradientStop { position: 0.0; color: Commons.Color.accent }
            GradientStop { position: 1.0; color: Qt.rgba(Commons.Color.accent.r * 0.65, Commons.Color.accent.g * 0.85, 1.0, 0.9) }
          }

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F0674}"
            color: Commons.Color.background
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
          }
        }

        // Prompt input field
        Item {
          width: parent.width - Style.space(130)
          height: Style.space(38)
          anchors.verticalCenter: parent.verticalCenter

          TextInput {
            id: promptInput
            anchors.fill: parent
            verticalAlignment: TextInput.AlignVCenter
            color: Commons.Color.foreground
            selectionColor: Commons.Color.accent
            selectedTextColor: Commons.Color.background
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            clip: true
            text: view.queryText
            onTextChanged: view.queryText = text
            onAccepted: view.submitQuery()
            Keys.onEscapePressed: view.dismissRequested()
          }

          Text {
            anchors.fill: promptInput
            verticalAlignment: Text.AlignVCenter
            visible: promptInput.text.length === 0
            textFormat: Text.PlainText
            text: view.t("assistant.placeholder")
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            elide: Text.ElideRight
          }
        }

        // Voice button
        Rectangle {
          width: Style.space(36)
          height: Style.space(36)
          radius: width / 2
          anchors.verticalCenter: parent.verticalCenter
          color: micMouse.containsMouse
            ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.25)
            : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.1)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F036C}"
            color: view.hasVoiceCli ? Commons.Color.foreground : Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: micMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: view.triggerVoice()
          }
        }

        // Send button
        Rectangle {
          width: Style.space(36)
          height: Style.space(36)
          radius: width / 2
          anchors.verticalCenter: parent.verticalCenter
          color: view.queryText.trim().length > 0
            ? Commons.Color.accent
            : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.1)

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F005D}"
            color: view.queryText.trim().length > 0 ? Commons.Color.background : Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: view.submitQuery()
          }
        }
      }

      Text {
        width: parent.width
        leftPadding: Style.space(48)
        textFormat: Text.PlainText
        text: view.statusMessage.length > 0 ? view.statusMessage : view.t("assistant.hint")
        color: view.statusMessage.length > 0 ? Commons.Color.accent : Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Math.max(10, Style.font.bodySmall - 1)
        elide: Text.ElideRight
      }
    }
  }
}
