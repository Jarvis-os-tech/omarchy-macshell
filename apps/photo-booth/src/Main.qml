import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1020
    height: 760
    minimumWidth: 720
    minimumHeight: 540
    visible: true
    title: qsTr("Photo Booth")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color surfaceColor: theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.18)
    readonly property color elevatedColor: theme.light ? Qt.darker(theme.background, 1.08) : Qt.lighter(theme.background, 1.32)
    readonly property color borderColor: theme.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.11)
    readonly property color mutedText: theme.colors.muted || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.58)
    readonly property int cornerRadius: theme.radius > 0 ? Math.min(12, theme.radius) : 8
    readonly property int smallRadius: theme.radius > 0 ? Math.min(6, theme.radius) : 4
    readonly property bool typing: importDialog.opened || deleteConfirm.opened || cameraMenuPopup.opened
    property string pendingDeletePath: ""
    property real flashOpacity: 0.0

    function filterOverlayColor() {
        switch (backend.activeFilter) {
        case 1: return Qt.rgba(0.15, 0.15, 0.15, 0.35) // Mono tint cue on live VideoOutput
        case 2: return Qt.rgba(0.44, 0.26, 0.08, 0.28) // Sepia
        case 3: return Qt.rgba(1.00, 0.45, 0.18, 0.12) // Vivid warm pop
        case 4: return Qt.rgba(0.12, 0.48, 0.92, 0.20) // Cool
        case 5: return Qt.rgba(0.45, 0.34, 0.18, 0.24) // Vintage
        default: return "transparent"
        }
    }

    Connections {
        target: backend
        function onFlashRequested() {
            flashAnim.restart()
        }
    }

    NumberAnimation {
        id: flashAnim
        target: win
        property: "flashOpacity"
        from: 0.92
        to: 0.0
        duration: 280
        easing.type: Easing.OutCubic
    }

    Shortcut { sequence: "Space"; enabled: !win.typing; onActivated: backend.triggerShutter() }
    Shortcut { sequence: "E"; enabled: !win.typing; onActivated: backend.showEffects = !backend.showEffects }
    Shortcut { sequence: "M"; enabled: !win.typing; onActivated: backend.mirror = !backend.mirror }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.captureMode = 0 }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.captureMode = 1 }
    Shortcut { sequence: "Escape"; enabled: backend.isCountingDown || backend.viewingSavedItem; onActivated: { if (backend.isCountingDown) backend.cancelCountdown(); else backend.backToCamera() } }
    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: helpPopup.opened ? helpPopup.close() : helpPopup.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing; onActivated: Qt.quit() }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top bar.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                color: win.surfaceColor

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 8

                    Label {
                        text: qsTr("Photo Booth")
                        font.pixelSize: 15
                        font.bold: true
                    }

                    // Camera / Preview status pill.
                    Rectangle {
                        Layout.preferredHeight: 24
                        implicitWidth: statusRow.implicitWidth + 16
                        radius: 12
                        color: backend.liveCameraEnabled
                               ? Qt.rgba(0.19, 0.82, 0.35, 0.18)
                               : (backend.testPreviewMode
                                  ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                                  : Qt.rgba(1.0, 0.27, 0.23, 0.18))

                        RowLayout {
                            id: statusRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 7
                                Layout.preferredHeight: 7
                                radius: 3.5
                                color: backend.liveCameraEnabled
                                       ? "#30d158"
                                       : (backend.testPreviewMode ? theme.accent : "#ff453a")
                            }

                            Label {
                                text: backend.activeCameraName
                                textFormat: Text.PlainText
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Recording badge.
                    Rectangle {
                        visible: backend.isRecording
                        Layout.preferredHeight: 24
                        implicitWidth: recRow.implicitWidth + 16
                        radius: 12
                        color: "#ff453a"

                        RowLayout {
                            id: recRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 7
                                Layout.preferredHeight: 7
                                radius: 3.5
                                color: "white"
                            }
                            Label {
                                text: qsTr("REC %1").arg(backend.recordingLabel)
                                textFormat: Text.PlainText
                                font.pixelSize: 11
                                font.bold: true
                                color: "white"
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        text: backend.countdownEnabled ? qsTr("Timer 3s") : qsTr("Timer Off")
                        implicitHeight: 30
                        topPadding: 4
                        bottomPadding: 4
                        leftPadding: 12
                        rightPadding: 12
                        font.pixelSize: 11
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.countdownEnabled = !backend.countdownEnabled
                    }

                    Button {
                        text: backend.mirror ? qsTr("Mirrored") : qsTr("Normal View")
                        implicitHeight: 30
                        topPadding: 4
                        bottomPadding: 4
                        leftPadding: 12
                        rightPadding: 12
                        font.pixelSize: 11
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.mirror = !backend.mirror
                    }

                    Button {
                        objectName: "testPreviewButton"
                        text: backend.testPreviewMode ? qsTr("Exit Preview") : qsTr("Test Preview")
                        implicitHeight: 30
                        topPadding: 4
                        bottomPadding: 4
                        leftPadding: 12
                        rightPadding: 12
                        font.pixelSize: 11
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.testPreviewMode = !backend.testPreviewMode
                    }

                    Button {
                        text: qsTr("Import")
                        implicitHeight: 30
                        topPadding: 4
                        bottomPadding: 4
                        leftPadding: 12
                        rightPadding: 12
                        font.pixelSize: 11
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: {
                            importPathField.text = ""
                            importErrorLabel.text = ""
                            importDialog.open()
                        }
                    }

                    ToolButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        text: "?"
                        font.bold: true
                        focusPolicy: Qt.NoFocus
                        onClicked: helpPopup.opened ? helpPopup.close() : helpPopup.open()
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: win.borderColor
                }
            }

            // Inline status toast.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: backend.statusMessage.length > 0 ? 30 : 0
                visible: backend.statusMessage.length > 0
                color: backend.statusIsError
                       ? Qt.rgba(0.95, 0.28, 0.25, 0.16)
                       : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 8

                    Label {
                        Layout.fillWidth: true
                        text: backend.statusMessage
                        textFormat: Text.PlainText
                        font.pixelSize: 12
                        color: backend.statusIsError ? (theme.colors.red || "#ff6b6b") : theme.foreground
                        elide: Text.ElideRight
                    }

                    ToolButton {
                        implicitWidth: 22
                        implicitHeight: 22
                        text: "\u00D7"
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.clearStatus()
                    }
                }
            }

            // Main cinema stage.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: stageFrame
                    anchors.fill: parent
                    anchors.margins: 14
                    radius: win.cornerRadius
                    color: "#0b0d12"
                    border.color: win.borderColor
                    clip: true

                    // 1. Live camera preview (lazily loaded ONLY when liveCameraEnabled is true).
                    Loader {
                        id: cameraLoader
                        anchors.fill: parent
                        active: backend.liveCameraEnabled && !backend.viewingSavedItem
                        sourceComponent: liveCameraComponent
                    }

                    Component {
                        id: liveCameraComponent
                        Item {
                            anchors.fill: parent
                            // Inline QtMultimedia import wrapped via dynamic component string would fail lint;
                            // load dedicated LiveCamera.qml lazily so offscreen tests never trigger FFmpeg probe.
                            Loader {
                                anchors.fill: parent
                                source: "qrc:/LiveCamera.qml"
                            }
                        }
                    }

                    // 2. Test preview / imported studio image with real C++ pixel filters.
                    Image {
                        objectName: "testPreviewImage"
                        anchors.fill: parent
                        visible: backend.testPreviewMode && !backend.viewingSavedItem
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        source: (backend.testPreviewMode && !backend.viewingSavedItem)
                                ? ("image://booth/live/" + backend.activeFilter + "/" + backend.previewVersion + (backend.mirror ? "m" : "n"))
                                : ""
                    }

                    // 3. Selected saved photo / video card from the filmstrip.
                    Item {
                        anchors.fill: parent
                        visible: backend.viewingSavedItem

                        Image {
                            anchors.fill: parent
                            visible: backend.viewingSavedItem && !backend.selectedItem.isVideo
                            fillMode: Image.PreserveAspectFit
                            source: (backend.viewingSavedItem && !backend.selectedItem.isVideo)
                                    ? backend.selectedItem.url : ""
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: backend.viewingSavedItem && backend.selectedItem.isVideo
                            spacing: 12

                            Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: "\u25B6"
                                font.pixelSize: 48
                                color: "#e6e6e9"
                            }
                            Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: backend.viewingSavedItem ? backend.selectedItem.name : ""
                                textFormat: Text.PlainText
                                font.pixelSize: 15
                                color: "#e6e6e9"
                            }
                            Button {
                                Layout.alignment: Qt.AlignHCenter
                                text: qsTr("Open Video")
                                Material.roundedScale: theme.radius
                                onClicked: backend.openItem(backend.selectedItem.path)
                            }
                        }

                        // Action overlay for viewing a saved item.
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 46
                            color: Qt.rgba(0, 0, 0, 0.56)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Button {
                                    text: qsTr("Back to Camera")
                                    implicitHeight: 30
                                    topPadding: 4
                                    bottomPadding: 4
                                    leftPadding: 10
                                    rightPadding: 10
                                    font.pixelSize: 11
                                    Material.roundedScale: theme.radius
                                    onClicked: backend.backToCamera()
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: backend.viewingSavedItem ? backend.selectedItem.name : ""
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                    color: "white"
                                    elide: Text.ElideRight
                                }

                                Button {
                                    text: qsTr("Open")
                                    implicitHeight: 30
                                    topPadding: 4
                                    bottomPadding: 4
                                    leftPadding: 10
                                    rightPadding: 10
                                    font.pixelSize: 11
                                    Material.roundedScale: theme.radius
                                    onClicked: backend.openItem(backend.selectedItem.path)
                                }

                                Button {
                                    text: qsTr("Reveal")
                                    implicitHeight: 30
                                    topPadding: 4
                                    bottomPadding: 4
                                    leftPadding: 10
                                    rightPadding: 10
                                    font.pixelSize: 11
                                    Material.roundedScale: theme.radius
                                    onClicked: backend.revealItem(backend.selectedItem.path)
                                }

                                Button {
                                    text: qsTr("Delete")
                                    implicitHeight: 30
                                    topPadding: 4
                                    bottomPadding: 4
                                    leftPadding: 10
                                    rightPadding: 10
                                    font.pixelSize: 11
                                    Material.roundedScale: theme.radius
                                    onClicked: {
                                        win.pendingDeletePath = backend.selectedItem.path
                                        deleteConfirm.open()
                                    }
                                }
                            }
                        }
                    }

                    // 4. Graceful "No Camera Detected" state.
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 14
                        visible: !backend.liveCameraEnabled && !backend.testPreviewMode && !backend.viewingSavedItem

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: "\u25CB"
                            font.pixelSize: 54
                            color: "#8e92a4"
                        }

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: backend.cameraError.length > 0 ? backend.cameraError : qsTr("No Camera Detected")
                            textFormat: Text.PlainText
                            font.pixelSize: 20
                            font.bold: true
                            color: "#e6e6e9"
                        }

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.maximumWidth: 420
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: qsTr("Connect a webcam, import a preview image, or use Test Preview to try filters and the countdown shutter.")
                            font.pixelSize: 13
                            color: "#9aa0b0"
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 10

                            Button {
                                id: tryPreviewBtn
                                text: qsTr("Use Test Preview")
                                highlighted: true
                                Material.roundedScale: theme.radius
                                contentItem: Label {
                                    text: tryPreviewBtn.text
                                    font: tryPreviewBtn.font
                                    color: theme.accentForeground
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                onClicked: backend.testPreviewMode = true
                            }

                            Button {
                                text: qsTr("Retry Camera")
                                Material.roundedScale: theme.radius
                                onClicked: {
                                    backend.clearCameraError()
                                    backend.refreshCameras()
                                }
                            }
                        }
                    }

                    // Live subtle tint hint overlay for VideoOutput mode.
                    Rectangle {
                        anchors.fill: parent
                        visible: backend.liveCameraEnabled && !backend.viewingSavedItem && backend.activeFilter > 0
                        color: win.filterOverlayColor()
                    }

                    // 3-2-1 Countdown badge.
                    Rectangle {
                        objectName: "countdownBadge"
                        anchors.centerIn: parent
                        width: 112
                        height: 112
                        radius: 56
                        visible: backend.isCountingDown
                        color: Qt.rgba(0, 0, 0, 0.58)
                        border.color: Qt.rgba(1, 1, 1, 0.4)
                        border.width: 2

                        Label {
                            anchors.centerIn: parent
                            text: String(backend.countdownValue)
                            textFormat: Text.PlainText
                            font.pixelSize: 56
                            font.bold: true
                            color: "white"
                        }
                    }

                    // Shutter white flash overlay.
                    Rectangle {
                        anchors.fill: parent
                        color: "white"
                        opacity: win.flashOpacity
                        visible: win.flashOpacity > 0.01
                    }
                }
            }

            // Live filter strip (Normal, Mono, Sepia, Vivid, Cool, Vintage).
            Rectangle {
                id: filterStrip
                objectName: "filterStrip"
                Layout.fillWidth: true
                Layout.preferredHeight: backend.showEffects ? 86 : 0
                visible: backend.showEffects
                color: win.surfaceColor

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 10

                    Repeater {
                        model: backend.filters
                        delegate: Item {
                            required property var modelData
                            Layout.preferredWidth: 96
                            Layout.preferredHeight: 68

                            Rectangle {
                                anchors.fill: parent
                                radius: win.smallRadius
                                color: "#151821"
                                border.color: backend.activeFilter === modelData.index ? theme.accent : win.borderColor
                                border.width: backend.activeFilter === modelData.index ? 2.5 : 1
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    fillMode: Image.PreserveAspectCrop
                                    cache: false
                                    source: "image://booth/thumb/" + modelData.index + "/" + backend.previewVersion
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 20
                                    color: Qt.rgba(0, 0, 0, 0.58)

                                    Label {
                                        anchors.centerIn: parent
                                        text: modelData.name
                                        textFormat: Text.PlainText
                                        font.pixelSize: 10
                                        font.bold: backend.activeFilter === modelData.index
                                        color: "white"
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: backend.activeFilter = modelData.index
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: win.borderColor
                }
            }

            // Bottom macOS Photo Booth control bar (Mode selector | Red Shutter | Effects & Camera).
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                color: win.surfaceColor

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: win.borderColor
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18

                    // Left: Photo / Video mode selector.
                    Rectangle {
                        Layout.preferredWidth: 152
                        Layout.preferredHeight: 34
                        radius: win.smallRadius
                        color: win.elevatedColor
                        border.color: win.borderColor

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 2
                            spacing: 2

                            Repeater {
                                model: [qsTr("Photo"), qsTr("Video")]
                                delegate: Rectangle {
                                    required property int index
                                    required property string modelData
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: Math.max(2, win.smallRadius - 2)
                                    color: backend.captureMode === index ? theme.accent : "transparent"

                                    Label {
                                        anchors.centerIn: parent
                                        text: modelData
                                        textFormat: Text.PlainText
                                        font.pixelSize: 12
                                        font.bold: backend.captureMode === index
                                        color: backend.captureMode === index ? theme.accentForeground : theme.foreground
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: backend.captureMode = index
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Center: Iconic red circular shutter button.
                    Rectangle {
                        objectName: "shutterButton"
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: 28
                        color: "transparent"
                        border.color: theme.light ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(1, 1, 1, 0.45)
                        border.width: 3

                        Rectangle {
                            anchors.centerIn: parent
                            width: backend.isRecording ? 24 : 44
                            height: backend.isRecording ? 24 : 44
                            radius: backend.isRecording ? 5 : 22
                            color: backend.isCountingDown ? "#ff9f0a" : "#ff453a"
                            scale: shutterMouse.pressed ? 0.90 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: shutterMouse
                            anchors.fill: parent
                            onClicked: backend.triggerShutter()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Right: Effects toggle + Camera selector + Open Folder.
                    RowLayout {
                        spacing: 8

                        Button {
                            id: effectsToggleBtn
                            objectName: "effectsToggleButton"
                            text: qsTr("Effects")
                            implicitHeight: 32
                            font.pixelSize: 12
                            highlighted: backend.showEffects
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.showEffects = !backend.showEffects
                            contentItem: Label {
                                text: effectsToggleBtn.text
                                font: effectsToggleBtn.font
                                color: backend.showEffects ? theme.accentForeground : theme.foreground
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        Button {
                            visible: backend.cameras.length > 0
                            text: qsTr("Camera")
                            implicitHeight: 32
                            font.pixelSize: 12
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: cameraMenuPopup.open()
                        }

                        Button {
                            text: qsTr("Folder")
                            implicitHeight: 32
                            font.pixelSize: 12
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.openLibraryFolder()
                        }
                    }
                }
            }

            // Filmstrip gallery persisted in ~/Pictures/Photo Booth/.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                color: theme.background

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: win.borderColor
                }

                ListView {
                    id: filmstrip
                    objectName: "filmstrip"
                    anchors.fill: parent
                    anchors.margins: 8
                    orientation: ListView.Horizontal
                    spacing: 8
                    clip: true
                    model: backend.libraryItems
                    onCountChanged: if (count > 0) positionViewAtEnd()

                    delegate: Rectangle {
                        required property int index
                        required property var modelData
                        width: 96
                        height: 72
                        radius: win.smallRadius
                        color: win.surfaceColor
                        border.color: backend.selectedItemIndex === index ? theme.accent : win.borderColor
                        border.width: backend.selectedItemIndex === index ? 2.5 : 1
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 2
                            visible: !modelData.isVideo
                            fillMode: Image.PreserveAspectCrop
                            source: modelData.isVideo ? "" : modelData.url
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: modelData.isVideo
                            color: "#1b1f2a"

                            Label {
                                anchors.centerIn: parent
                                text: "\u25B6"
                                font.pixelSize: 22
                                color: "white"
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                backend.selectItem(index)
                                if (mouse.button === Qt.RightButton) {
                                    win.pendingDeletePath = modelData.path
                                    itemContextMenu.popup()
                                }
                            }
                            onDoubleClicked: backend.openItem(modelData.path)
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: backend.libraryItems.length === 0
                    text: qsTr("Captured photos and videos appear here")
                    font.pixelSize: 12
                    color: win.mutedText
                }
            }
        }
    }

    Menu {
        id: itemContextMenu
        MenuItem {
            text: qsTr("Open")
            onTriggered: if (backend.viewingSavedItem) backend.openItem(backend.selectedItem.path)
        }
        MenuItem {
            text: qsTr("Reveal in Folder")
            onTriggered: if (backend.viewingSavedItem) backend.revealItem(backend.selectedItem.path)
        }
        MenuItem {
            text: qsTr("Delete")
            onTriggered: deleteConfirm.open()
        }
    }

    Popup {
        id: cameraMenuPopup
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 16
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }

        ColumnLayout {
            spacing: 8
            Label { text: qsTr("Select Camera"); font.bold: true }
            Repeater {
                model: backend.cameras
                delegate: Button {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.description
                    highlighted: backend.selectedCameraIndex === modelData.index && !backend.testPreviewMode
                    Material.roundedScale: theme.radius
                    onClicked: {
                        backend.selectedCameraIndex = modelData.index
                        cameraMenuPopup.close()
                    }
                }
            }
        }
    }

    Dialog {
        id: importDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Import Preview Image")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onOpened: importPathField.forceActiveFocus()

        Item {
            implicitWidth: 380
            implicitHeight: importCol.implicitHeight

            ColumnLayout {
                id: importCol
                anchors.fill: parent
                spacing: 10
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    TextField {
                        id: importPathField
                        Layout.fillWidth: true
                        placeholderText: qsTr("Path to image file")
                        selectByMouse: true
                    }

                    Button {
                        text: qsTr("Browse")
                        Material.roundedScale: theme.radius
                        onClicked: {
                            importDialog.close()
                            backend.browseForPhoto()
                        }
                    }
                }

                Label {
                    id: importErrorLabel
                    Layout.fillWidth: true
                    visible: text.length > 0
                    textFormat: Text.PlainText
                    font.pixelSize: 11
                    color: theme.colors.red || "#ff6b6b"
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    Button {
                        text: qsTr("Cancel")
                        Material.roundedScale: theme.radius
                        onClicked: importDialog.close()
                    }
                    Button {
                        id: loadBtn
                        text: qsTr("Load")
                        highlighted: true
                        Material.roundedScale: theme.radius
                        contentItem: Label {
                            text: loadBtn.text
                            font: loadBtn.font
                            color: theme.accentForeground
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: {
                            if (backend.importPhotoFile(importPathField.text))
                                importDialog.close()
                            else
                                importErrorLabel.text = backend.statusMessage
                        }
                    }
                }
            }
        }
    }

    Dialog {
        id: deleteConfirm
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Delete Item")
        standardButtons: Dialog.Yes | Dialog.Cancel
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onAccepted: {
            if (win.pendingDeletePath.length > 0)
                backend.deleteItem(win.pendingDeletePath)
            win.pendingDeletePath = ""
        }

        Label {
            width: 300
            text: qsTr("Delete this item from ~/Pictures/Photo Booth?")
            wrapMode: Text.Wrap
        }
    }

    Popup {
        id: helpPopup
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Keyboard Shortcuts")
                font.pixelSize: 15
                font.bold: true
            }

            Repeater {
                model: [
                    { keys: "Space", action: qsTr("Take photo or start/stop video") },
                    { keys: "1 / 2", action: qsTr("Switch Photo or Video mode") },
                    { keys: "E", action: qsTr("Show or hide Effects strip") },
                    { keys: "M", action: qsTr("Toggle mirror preview") },
                    { keys: "Escape", action: qsTr("Cancel countdown or return to camera") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24

                    Label {
                        Layout.preferredWidth: 88
                        text: modelData.keys
                        color: theme.accent
                        font.bold: true
                    }
                    Label {
                        text: modelData.action
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
