import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 600
    height: 540
    minimumWidth: 460
    minimumHeight: 400
    visible: true
    title: qsTr("Force Quit Applications")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color glassSurface: theme.light ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color hairline: theme.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.12)
    readonly property color subtleText: theme.colors.dark_foreground || (theme.light ? "#55555a" : "#a1a1aa")
    readonly property color dangerColor: theme.colors.red || "#ff453a"
    readonly property color successColor: theme.colors.green || "#30d158"
    readonly property int cardRadius: Math.max(8, theme.radius > 0 ? theme.radius : 12)
    readonly property int ctrlRadius: Math.min(8, cardRadius)

    readonly property var selectedWindow: {
        if (windowList.currentIndex >= 0 && windowList.currentIndex < backend.windows.length)
            return backend.windows[windowList.currentIndex]
        return null
    }

    readonly property bool typing: filterField.activeFocus || confirmDialog.opened || helpDialog.opened

    Shortcut { sequences: [StandardKey.Find]; onActivated: filterField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+R"; onActivated: backend.refresh() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Up"; enabled: !confirmDialog.opened && !helpDialog.opened; onActivated: windowList.decrementCurrentIndex() }
    Shortcut { sequence: "Down"; enabled: !confirmDialog.opened && !helpDialog.opened; onActivated: windowList.incrementCurrentIndex() }
    Shortcut { sequence: "Return"; enabled: !win.typing && win.selectedWindow !== null; onActivated: backend.focusWindow(win.selectedWindow.address) }
    Shortcut { sequence: "Ctrl+K"; enabled: win.selectedWindow !== null && !win.selectedWindow.isSelf; onActivated: confirmDialog.open() }
    Shortcut { sequence: "Delete"; enabled: !win.typing && win.selectedWindow !== null && !win.selectedWindow.isSelf; onActivated: confirmDialog.open() }
    Shortcut { sequence: "Ctrl+W"; enabled: win.selectedWindow !== null; onActivated: backend.quitWindow(win.selectedWindow.address, win.selectedWindow.title) }
    Shortcut { sequence: "F1"; onActivated: helpDialog.open() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Escape"; onActivated: {
        if (confirmDialog.opened) confirmDialog.close()
        else if (helpDialog.opened) helpDialog.close()
        else if (filterField.text !== "") { filterField.text = ""; filterField.focus = false }
        else Qt.quit()
    }}

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Title & refresh row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                ColumnLayout {
                    spacing: 2
                    Label {
                        text: qsTr("Force Quit Applications")
                        font.pixelSize: 18
                        font.bold: true
                    }
                    Label {
                        text: qsTr("%n open windows", "", backend.totalCount)
                        font.pixelSize: 12
                        color: win.subtleText
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                BusyIndicator {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    running: backend.refreshing
                    visible: backend.refreshing
                }

                Button {
                    text: qsTr("Refresh")
                    Material.roundedScale: win.ctrlRadius
                    onClicked: backend.refresh()
                }
            }

            // Search + sort pills
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextField {
                    id: filterField
                    objectName: "filterField"
                    Layout.fillWidth: true
                    placeholderText: qsTr("Filter windows…")
                    text: backend.filterText
                    onTextChanged: backend.filterText = text
                    selectByMouse: true
                    Material.roundedScale: win.ctrlRadius
                }

                Repeater {
                    model: [
                        { id: "name", label: qsTr("Name") },
                        { id: "memory", label: qsTr("Memory") },
                        { id: "pid", label: qsTr("PID") },
                        { id: "workspace", label: qsTr("Space") }
                    ]
                    delegate: Button {
                        id: sortBtn
                        required property var modelData
                        text: modelData.label
                        highlighted: backend.sortMode === modelData.id
                        Material.roundedScale: win.ctrlRadius
                        contentItem: Label {
                            text: sortBtn.text
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            color: sortBtn.highlighted ? theme.accentForeground : theme.foreground
                            font.pixelSize: 12
                            textFormat: Text.PlainText
                        }
                        onClicked: backend.sortMode = modelData.id
                    }
                }
            }

            // Status / error banner
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 36 : 0
                visible: backend.statusMessage !== "" || backend.errorMessage !== ""
                radius: win.ctrlRadius
                color: backend.errorMessage !== ""
                    ? Qt.rgba(win.dangerColor.r, win.dangerColor.g, win.dangerColor.b, 0.16)
                    : Qt.rgba(win.successColor.r, win.successColor.g, win.successColor.b, 0.14)
                border.color: backend.errorMessage !== "" ? win.dangerColor : win.successColor
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    Label {
                        Layout.fillWidth: true
                        text: backend.errorMessage !== "" ? backend.errorMessage : backend.statusMessage
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Button {
                        flat: true
                        text: qsTr("Dismiss")
                        onClicked: backend.clearMessages()
                    }
                }
            }

            // Glass window list card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: win.cardRadius
                color: win.glassSurface
                border.color: win.hairline
                border.width: 1

                ListView {
                    id: windowList
                    objectName: "windowList"
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 3
                    model: backend.windows
                    currentIndex: backend.windows.length > 0 ? 0 : -1

                    delegate: Rectangle {
                        id: rowItem
                        required property int index
                        required property var modelData
                        readonly property bool isCurrent: ListView.isCurrentItem
                        width: ListView.view.width
                        height: 52
                        radius: win.ctrlRadius
                        color: rowItem.isCurrent
                            ? theme.accent
                            : (rowHover.hovered ? Qt.rgba(1, 1, 1, theme.light ? 0.45 : 0.05) : "transparent")

                        HoverHandler { id: rowHover }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 10

                            // App monogram badge
                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 8
                                color: rowItem.isCurrent
                                    ? Qt.rgba(0, 0, 0, 0.14)
                                    : (modelData.isSelf ? win.subtleText : theme.colors.selection || "#3a3a3c")

                                Label {
                                    anchors.centerIn: parent
                                    text: (modelData.appClass || "?").slice(0, 1).toUpperCase()
                                    font.pixelSize: 14
                                    font.bold: true
                                    color: rowItem.isCurrent ? theme.accentForeground : theme.foreground
                                    textFormat: Text.PlainText
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                    color: rowItem.isCurrent ? theme.accentForeground : theme.foreground
                                    textFormat: Text.PlainText
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.appClass + (modelData.isSelf ? "  •  " + qsTr("This window") : "")
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    color: rowItem.isCurrent ? theme.accentForeground : win.subtleText
                                    opacity: rowItem.isCurrent ? 0.85 : 1.0
                                    textFormat: Text.PlainText
                                }
                            }

                            Rectangle {
                                radius: 5
                                color: rowItem.isCurrent ? Qt.rgba(0, 0, 0, 0.14) : win.hairline
                                Layout.preferredWidth: wsLabel.implicitWidth + 12
                                Layout.preferredHeight: 22
                                Label {
                                    id: wsLabel
                                    anchors.centerIn: parent
                                    text: qsTr("WS %1").arg(modelData.workspace)
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: rowItem.isCurrent ? theme.accentForeground : theme.foreground
                                    textFormat: Text.PlainText
                                }
                            }

                            ColumnLayout {
                                spacing: 1
                                Label {
                                    Layout.alignment: Qt.AlignRight
                                    text: qsTr("%1 MB").arg(modelData.memoryMb)
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: rowItem.isCurrent ? theme.accentForeground : theme.foreground
                                    textFormat: Text.PlainText
                                }
                                Label {
                                    Layout.alignment: Qt.AlignRight
                                    text: qsTr("PID %1").arg(modelData.pid)
                                    font.pixelSize: 10
                                    color: rowItem.isCurrent ? theme.accentForeground : win.subtleText
                                    opacity: rowItem.isCurrent ? 0.85 : 1.0
                                    textFormat: Text.PlainText
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: windowList.currentIndex = index
                            onDoubleClicked: backend.focusWindow(modelData.address)
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: backend.windows.length === 0
                    text: backend.available
                        ? (backend.filterText !== "" ? qsTr("No matching windows.") : qsTr("No open windows reported by Hyprland."))
                        : qsTr("Hyprland IPC unavailable.")
                    color: win.subtleText
                    font.pixelSize: 13
                }
            }

            // macOS explanatory note
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("If an app doesn't respond for a while, select its name and click Force Quit. Unsaved changes in that app will be lost.")
                font.pixelSize: 11
                color: win.subtleText
            }

            // Action buttons footer
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Button {
                    text: qsTr("Focus")
                    enabled: win.selectedWindow !== null
                    Material.roundedScale: win.ctrlRadius
                    onClicked: backend.focusWindow(win.selectedWindow.address)
                }

                Button {
                    text: qsTr("Relaunch")
                    enabled: win.selectedWindow !== null && !win.selectedWindow.isSelf
                    Material.roundedScale: win.ctrlRadius
                    onClicked: backend.relaunchWindow(win.selectedWindow.address, win.selectedWindow.pid, win.selectedWindow.appClass)
                }

                Item { Layout.fillWidth: true }

                Button {
                    text: qsTr("Quit")
                    enabled: win.selectedWindow !== null && !win.selectedWindow.isSelf
                    Material.roundedScale: win.ctrlRadius
                    onClicked: backend.quitWindow(win.selectedWindow.address, win.selectedWindow.title)
                }

                Button {
                    id: forceQuitBtn
                    objectName: "forceQuitButton"
                    text: qsTr("Force Quit")
                    enabled: win.selectedWindow !== null && !win.selectedWindow.isSelf
                    highlighted: true
                    Material.accent: win.dangerColor
                    Material.roundedScale: win.ctrlRadius
                    contentItem: Label {
                        text: forceQuitBtn.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: "#ffffff"
                        font.bold: true
                        font.pixelSize: 13
                        textFormat: Text.PlainText
                    }
                    onClicked: confirmDialog.open()
                }
            }
        }
    }

    // Confirmation dialog sheet
    Dialog {
        id: confirmDialog
        objectName: "confirmDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Force quit this application?")
        Material.roundedScale: win.cardRadius
        background: Rectangle {
            color: theme.background
            border.color: win.dangerColor
            border.width: 1
            radius: win.cardRadius
        }
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: {
            if (win.selectedWindow !== null)
                backend.forceQuitPid(win.selectedWindow.pid, win.selectedWindow.title)
        }

        ColumnLayout {
            implicitWidth: 360
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: win.selectedWindow
                    ? qsTr("Are you sure you want to send SIGKILL to \"%1\" (PID %2)?").arg(win.selectedWindow.title).arg(win.selectedWindow.pid)
                    : ""
                font.pixelSize: 13
                font.bold: true
                textFormat: Text.PlainText
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Any unsaved changes will be lost immediately.")
                font.pixelSize: 12
                color: win.subtleText
            }
        }
    }

    Dialog {
        id: helpDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Keyboard Shortcuts")
        standardButtons: Dialog.Close
        Material.roundedScale: win.cardRadius
        background: Rectangle {
            color: theme.background
            border.color: win.hairline
            radius: win.cardRadius
        }
        ColumnLayout {
            implicitWidth: 320
            spacing: 6
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            Label { text: qsTr("Up / Down — Select window"); font.pixelSize: 13 }
            Label { text: qsTr("Enter — Focus selected window"); font.pixelSize: 13 }
            Label { text: qsTr("Ctrl+W — Quit gracefully"); font.pixelSize: 13 }
            Label { text: qsTr("Delete / Ctrl+K — Force Quit (confirm)"); font.pixelSize: 13 }
            Label { text: qsTr("Ctrl+F — Filter windows"); font.pixelSize: 13 }
            Label { text: qsTr("Ctrl+R / F5 — Refresh list"); font.pixelSize: 13 }
            Label { text: qsTr("Escape — Clear filter or close"); font.pixelSize: 13 }
        }
    }
}
