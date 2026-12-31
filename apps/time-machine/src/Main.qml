import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 980
    height: 640
    minimumWidth: 760
    minimumHeight: 500
    visible: true
    title: qsTr("Time Machine")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color glassSurface: theme.light ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color elevatedSurface: theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(1, 1, 1, 0.04)
    readonly property color hairline: theme.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.12)
    readonly property color subtleText: theme.colors.dark_foreground || (theme.light ? "#55555a" : "#a1a1aa")
    readonly property color warnColor: theme.colors.yellow || "#ff9f0a"
    readonly property color successColor: theme.colors.green || "#30d158"
    readonly property color dangerColor: theme.colors.red || "#ff453a"
    readonly property int cardRadius: Math.max(10, theme.radius > 0 ? theme.radius : 14)
    readonly property int ctrlRadius: Math.min(8, cardRadius)

    property int activeTab: 0

    Shortcut { sequence: "Up"; enabled: !helpDialog.opened; onActivated: backend.stepNewer() }
    Shortcut { sequence: "Down"; enabled: !helpDialog.opened; onActivated: backend.stepOlder() }
    Shortcut { sequence: "R"; enabled: !helpDialog.opened; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+R"; onActivated: backend.refresh() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "C"; enabled: !helpDialog.opened; onActivated: backend.copyCommand(backend.restoreCommand) }
    Shortcut { sequence: "1"; enabled: !helpDialog.opened; onActivated: win.activeTab = 0 }
    Shortcut { sequence: "2"; enabled: !helpDialog.opened; onActivated: win.activeTab = 1 }
    Shortcut { sequence: "3"; enabled: !helpDialog.opened; onActivated: win.activeTab = 2 }
    Shortcut { sequence: "F1"; onActivated: helpDialog.open() }
    Shortcut { sequence: "?"; enabled: !helpDialog.opened; onActivated: helpDialog.open() }
    Shortcut { sequence: "Escape"; onActivated: { if (helpDialog.opened) helpDialog.close(); else Qt.quit() } }
    Shortcut { sequence: "Q"; enabled: !helpDialog.opened; onActivated: Qt.quit() }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Subtle Time Machine ambient horizon tint
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: theme.light ? "#eef2f7" : Qt.darker(theme.background, 1.25) }
                GradientStop { position: 0.5; color: theme.background }
                GradientStop { position: 1.0; color: theme.light ? "#e2e8f0" : Qt.lighter(theme.background, 1.12) }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    radius: 10
                    color: win.successColor
                    Label {
                        anchors.centerIn: parent
                        text: "TM"
                        font.pixelSize: 13
                        font.bold: true
                        color: "#ffffff"
                    }
                }

                ColumnLayout {
                    spacing: 1
                    Label {
                        text: qsTr("Time Machine")
                        font.pixelSize: 20
                        font.bold: true
                    }
                    Label {
                        text: qsTr("Read-only Btrfs & Snapper snapshot browser")
                        font.pixelSize: 12
                        color: win.subtleText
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

                Button {
                    text: qsTr("Shortcuts")
                    Material.roundedScale: win.ctrlRadius
                    onClicked: helpDialog.open()
                }
            }

            // Status / Permission banner (honest fallback)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: bannerRow.implicitHeight + 22
                visible: backend.status !== "loading" && backend.status !== "ready"
                radius: win.cardRadius
                color: backend.status === "permission_required"
                    ? Qt.rgba(win.warnColor.r, win.warnColor.g, win.warnColor.b, 0.14)
                    : Qt.rgba(win.dangerColor.r, win.dangerColor.g, win.dangerColor.b, 0.12)
                border.color: backend.status === "permission_required" ? win.warnColor : win.dangerColor
                border.width: 1

                RowLayout {
                    id: bannerRow
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Label {
                            text: backend.statusTitle
                            font.pixelSize: 13
                            font.bold: true
                            textFormat: Text.PlainText
                        }
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: backend.statusDetail
                            font.pixelSize: 12
                            color: theme.foreground
                            opacity: 0.88
                            textFormat: Text.PlainText
                        }
                    }

                    Button {
                        text: qsTr("Copy list cmd")
                        Material.roundedScale: win.ctrlRadius
                        onClicked: backend.copyCommand(backend.listCommand)
                    }
                }
            }

            // Toast notification
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 34 : 0
                visible: backend.toastMessage !== ""
                radius: win.ctrlRadius
                color: Qt.rgba(win.successColor.r, win.successColor.g, win.successColor.b, 0.16)
                border.color: win.successColor
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    Label {
                        Layout.fillWidth: true
                        text: backend.toastMessage
                        font.pixelSize: 12
                        textFormat: Text.PlainText
                    }
                    Button {
                        flat: true
                        text: qsTr("Dismiss")
                        onClicked: backend.clearToast()
                    }
                }
            }

            // Main content + Timeline Rail
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16

                // Main panel
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // Tab switcher
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: [qsTr("Snapshot & Diff"), qsTr("Restore Guide"), qsTr("Storage & Tools")]
                            delegate: Button {
                                id: tabBtn
                                required property int index
                                required property string modelData
                                text: modelData
                                highlighted: win.activeTab === index
                                Material.roundedScale: win.ctrlRadius
                                contentItem: Label {
                                    text: tabBtn.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: tabBtn.highlighted ? theme.accentForeground : theme.foreground
                                    font.pixelSize: 12
                                    textFormat: Text.PlainText
                                }
                                onClicked: win.activeTab = index
                            }
                        }
                    }

                    // Stacked views
                    StackLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        currentIndex: win.activeTab

                        // Tab 0: Selected snapshot hero & diff
                        Item {
                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 12

                                // Hero card
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: heroCol.implicitHeight + 28
                                    radius: win.cardRadius
                                    color: win.glassSurface
                                    border.color: win.hairline

                                    ColumnLayout {
                                        id: heroCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label {
                                                text: backend.selectedSnapshot.id
                                                    ? qsTr("Snapshot #%1").arg(backend.selectedSnapshot.id)
                                                    : qsTr("No Snapshot Selected")
                                                font.pixelSize: 18
                                                font.bold: true
                                                textFormat: Text.PlainText
                                            }
                                            Rectangle {
                                                visible: backend.selectedSnapshot.isBooted === true
                                                radius: 6
                                                color: theme.accent
                                                Layout.preferredWidth: bootedLbl.implicitWidth + 12
                                                Layout.preferredHeight: 22
                                                Label {
                                                    id: bootedLbl
                                                    anchors.centerIn: parent
                                                    text: qsTr("Booted")
                                                    color: theme.accentForeground
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }
                                            Item { Layout.fillWidth: true }
                                            Label {
                                                text: backend.selectedSnapshot.date || "—"
                                                color: win.subtleText
                                                font.pixelSize: 12
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        Label {
                                            Layout.fillWidth: true
                                            wrapMode: Text.Wrap
                                            text: backend.selectedSnapshot.description
                                                || qsTr("Select a snapshot from the timeline rail, or run \"sudo snapper list\" in your terminal when elevated access is required.")
                                            font.pixelSize: 13
                                            textFormat: Text.PlainText
                                        }

                                        Label {
                                            visible: backend.selectedSnapshot.id !== undefined
                                            text: qsTr("Type: %1  •  Subvolume: %2  •  Used: %3  •  Source: %4")
                                                .arg(backend.selectedSnapshot.type || "—")
                                                .arg(backend.selectedSnapshot.subvolume || "/")
                                                .arg(backend.selectedSnapshot.usedSpace || "—")
                                                .arg(backend.selectedSnapshot.source || "—")
                                            font.pixelSize: 11
                                            color: win.subtleText
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }

                                // Diff preview card
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: win.cardRadius
                                    color: win.glassSurface
                                    border.color: win.hairline

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 8

                                        Label {
                                            text: qsTr("Snapshot Diff / Status Preview")
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        ScrollView {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            clip: true

                                            Label {
                                                width: parent.availableWidth
                                                wrapMode: Text.Wrap
                                                font.family: "monospace"
                                                font.pixelSize: 12
                                                color: backend.diffPreview !== "" ? theme.foreground : win.subtleText
                                                text: backend.diffPreview !== ""
                                                    ? backend.diffPreview
                                                    : qsTr("Diff output appears here when a readable snapshot is selected.\n\nRead-only safety: this app never modifies subvolumes or runs sudo automatically.")
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Tab 1: Safe Restore Guide
                        ScrollView {
                            clip: true
                            contentWidth: availableWidth

                            ColumnLayout {
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: [
                                        { title: qsTr("1. List all snapshots"), note: qsTr("Inspect every Snapper snapshot with root privileges."), cmd: backend.listCommand },
                                        { title: qsTr("2. Create a new snapshot"), note: qsTr("Capture the current system state before big updates."), cmd: backend.createCommand },
                                        { title: qsTr("3. Test boot into selected snapshot"), note: qsTr("Boot temporarily without overwriting your current system."), cmd: backend.bootCommand },
                                        { title: qsTr("4. Restore selected snapshot"), note: qsTr("Review carefully before running: rolls back the root subvolume."), cmd: backend.restoreCommand }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: cmdCol.implicitHeight + 16
                                        radius: win.cardRadius
                                        color: win.glassSurface
                                        border.color: win.hairline

                                        ColumnLayout {
                                            id: cmdCol
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 4

                                            Label { text: modelData.title; font.pixelSize: 13; font.bold: true }
                                            Label { text: modelData.note; font.pixelSize: 12; color: win.subtleText; wrapMode: Text.Wrap; Layout.fillWidth: true }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 34
                                                    radius: 6
                                                    color: win.elevatedSurface
                                                    border.color: win.hairline
                                                    Label {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.margins: 10
                                                        text: modelData.cmd
                                                        font.family: "monospace"
                                                        font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                        textFormat: Text.PlainText
                                                    }
                                                }
                                                Button {
                                                    text: qsTr("Copy")
                                                    Material.roundedScale: win.ctrlRadius
                                                    onClicked: backend.copyCommand(modelData.cmd)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Tab 2: Storage & Tools
                        ScrollView {
                            clip: true
                            contentWidth: availableWidth

                            ColumnLayout {
                                width: parent.width
                                spacing: 12

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: stCol.implicitHeight + 28
                                    radius: win.cardRadius
                                    color: win.glassSurface
                                    border.color: win.hairline

                                    ColumnLayout {
                                        id: stCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        Label { text: qsTr("Root Filesystem Storage"); font.pixelSize: 14; font.bold: true }
                                        ProgressBar {
                                            Layout.fillWidth: true
                                            from: 0; to: 1
                                            value: backend.storageInfo.usedRatio || 0
                                        }
                                        Label {
                                            text: qsTr("%1 GB used of %2 GB (%3 GB free)  •  Filesystem: %4")
                                                .arg(backend.storageInfo.usedGb || "—")
                                                .arg(backend.storageInfo.totalGb || "—")
                                                .arg(backend.storageInfo.freeGb || "—")
                                                .arg(backend.storageInfo.fsType || "—")
                                            font.pixelSize: 12
                                            color: win.subtleText
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: toolCol.implicitHeight + 28
                                    radius: win.cardRadius
                                    color: win.glassSurface
                                    border.color: win.hairline

                                    ColumnLayout {
                                        id: toolCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 8

                                        Label { text: qsTr("Snapshot Tools & Permissions"); font.pixelSize: 14; font.bold: true }

                                        Repeater {
                                            model: [
                                                { label: "snapper", ok: backend.tools["snapper"] },
                                                { label: "btrfs", ok: backend.tools["btrfs"] },
                                                { label: "omarchy-snapshot", ok: backend.tools["omarchy-snapshot"] },
                                                { label: qsTr("/.snapshots readable"), ok: backend.tools["snapshotsDirReadable"] },
                                                { label: qsTr("Boot snapshot store readable"), ok: backend.tools["bootStoreReadable"] }
                                            ]
                                            delegate: RowLayout {
                                                required property var modelData
                                                Layout.fillWidth: true
                                                Label { text: modelData.label; font.pixelSize: 13; Layout.fillWidth: true }
                                                Label {
                                                    text: modelData.ok ? qsTr("Available") : qsTr("Unavailable / Restricted")
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    color: modelData.ok ? win.successColor : win.warnColor
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Signature Time Machine Timeline Rail (right side)
                Rectangle {
                    Layout.preferredWidth: 230
                    Layout.fillHeight: true
                    radius: win.cardRadius
                    color: win.glassSurface
                    border.color: win.hairline

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                text: qsTr("Timeline")
                                font.pixelSize: 13
                                font.bold: true
                                Layout.fillWidth: true
                            }
                            Button {
                                id: newerBtn
                                enabled: backend.selectedIndex > 0
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 28
                                padding: 0
                                Material.roundedScale: win.ctrlRadius
                                contentItem: Label {
                                    text: "▲"
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: newerBtn.enabled ? theme.foreground : win.subtleText
                                }
                                onClicked: backend.stepNewer()
                            }
                            Button {
                                id: olderBtn
                                enabled: backend.selectedIndex >= 0 && backend.selectedIndex < backend.snapshots.length - 1
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 28
                                padding: 0
                                Material.roundedScale: win.ctrlRadius
                                contentItem: Label {
                                    text: "▼"
                                    font.pixelSize: 10
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: olderBtn.enabled ? theme.foreground : win.subtleText
                                }
                                onClicked: backend.stepOlder()
                            }
                        }

                        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: win.hairline }

                        ListView {
                            id: timelineList
                            objectName: "timelineList"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: backend.snapshots
                            currentIndex: backend.selectedIndex

                            delegate: Rectangle {
                                required property int index
                                required property var modelData
                                width: ListView.view.width
                                height: 54
                                radius: win.ctrlRadius
                                color: index === backend.selectedIndex
                                    ? theme.accent
                                    : (tickHover.hovered ? win.elevatedSurface : "transparent")
                                border.color: index === backend.selectedIndex ? theme.accent : win.hairline
                                border.width: 1

                                HoverHandler { id: tickHover }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 2
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label {
                                            text: qsTr("#%1").arg(modelData.id)
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: index === backend.selectedIndex ? theme.accentForeground : theme.foreground
                                            textFormat: Text.PlainText
                                        }
                                        Item { Layout.fillWidth: true }
                                        Label {
                                            text: modelData.type
                                            font.pixelSize: 10
                                            color: index === backend.selectedIndex ? theme.accentForeground : win.subtleText
                                            textFormat: Text.PlainText
                                        }
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: modelData.description
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        color: index === backend.selectedIndex ? theme.accentForeground : win.subtleText
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: backend.selectedIndex = index
                                }
                            }
                        }

                        // Locked/empty timeline visual ticks
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: backend.snapshots.length === 0
                            spacing: 8

                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: backend.status === "permission_required"
                                    ? qsTr("Locked — admin access needed to read snapshots")
                                    : qsTr("No snapshots on timeline")
                                font.pixelSize: 12
                                color: win.subtleText
                            }

                            Repeater {
                                model: 8
                                Rectangle {
                                    required property int index
                                    Layout.alignment: Qt.AlignRight
                                    Layout.preferredWidth: index % 2 === 0 ? 52 : 28
                                    Layout.preferredHeight: 3
                                    radius: 1.5
                                    color: win.hairline
                                }
                            }
                        }
                    }
                }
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
            Label { text: qsTr("Up / Down — Step timeline"); font.pixelSize: 13 }
            Label { text: qsTr("1–3 — Switch detail tab"); font.pixelSize: 13 }
            Label { text: qsTr("C — Copy restore command"); font.pixelSize: 13 }
            Label { text: qsTr("R / F5 — Refresh snapshots"); font.pixelSize: 13 }
            Label { text: qsTr("? / F1 — Show shortcuts"); font.pixelSize: 13 }
            Label { text: qsTr("Q / Escape — Quit"); font.pixelSize: 13 }
        }
    }
}
