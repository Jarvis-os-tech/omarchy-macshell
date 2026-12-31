import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1080
    height: 740
    minimumWidth: 820
    minimumHeight: 540
    visible: true
    title: qsTr("System Settings")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color glassSurface: theme.light ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color sidebarSurface: theme.light ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(1, 1, 1, 0.035)
    readonly property color hairline: theme.light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.10)
    readonly property color subtleText: theme.colors.dark_foreground || (theme.light ? "#55555a" : "#a1a1aa")
    readonly property color dangerColor: theme.colors.red || "#ff453a"
    readonly property color successColor: theme.colors.green || "#30d158"
    readonly property color warnColor: theme.colors.yellow || "#ff9f0a"
    readonly property int cardRadius: Math.max(8, theme.radius > 0 ? theme.radius : 12)
    readonly property int ctrlRadius: Math.min(8, cardRadius)

    property string currentPage: "appearance"
    property string sidebarQuery: ""
    property string shortcutQuery: ""
    property bool showAllPlugins: false
    property int editScreensaverSec: backend.idleScreensaverSec
    property int editLockSec: backend.idleLockSec

    Connections {
        target: backend
        function onPowerChanged() {
            win.editScreensaverSec = backend.idleScreensaverSec
            win.editLockSec = backend.idleLockSec
        }
    }

    readonly property bool typing: searchField.activeFocus || shortcutFilterField.activeFocus || helpDialog.opened

    readonly property var pages: [
        { id: "appearance",   title: qsTr("Appearance"),              badge: "A", badgeColor: "#0a84ff", keywords: "theme dark light wallpaper font icons sync bar dock animations glass rounding text" },
        { id: "displays",     title: qsTr("Displays"),                badge: "D", badgeColor: "#5e5ce6", keywords: "monitor resolution refresh scale rotate brightness night light mirror hyprland" },
        { id: "sound",        title: qsTr("Sound"),                   badge: "S", badgeColor: "#ff375f", keywords: "audio volume mute mic microphone pipewire sink output speaker switch" },
        { id: "network",      title: qsTr("Network"),                 badge: "N", badgeColor: "#007aff", keywords: "wifi wireless internet nmcli connection speedtest captive portal" },
        { id: "bluetooth",    title: qsTr("Bluetooth"),               badge: "B", badgeColor: "#0a84ff", keywords: "paired devices wireless headphones controller" },
        { id: "power",        title: qsTr("Power & Idle"),            badge: "P", badgeColor: "#30d158", keywords: "battery energy charging profile idle stay awake screensaver suspend lock timer" },
        { id: "keyboard",     title: qsTr("Keyboard & Input"),        badge: "K", badgeColor: "#8e8e93", keywords: "keymap layout touchpad touchscreen gaps fullscreen keybind shortcut hotkeys" },
        { id: "desktop",      title: qsTr("Desktop, Dock & Plugins"), badge: "W", badgeColor: "#ff9f0a", keywords: "dock bar visibility plugins wacos widgets hot corners gallery" },
        { id: "default-apps", title: qsTr("Default Apps"),            badge: "★", badgeColor: "#bf5af2", keywords: "browser editor terminal agent dictation default app" },
        { id: "privacy",      title: qsTr("Notifications & Privacy"), badge: "!", badgeColor: "#ff453a", keywords: "dnd do not disturb notifications crash capture security ssh fido2 fingerprint secure boot" },
        { id: "updates",      title: qsTr("System & Updates"),        badge: "U", badgeColor: "#32ade6", keywords: "version channel branch update restart shell hyprctl audio bluetooth wifi trackpad" },
        { id: "hooks",        title: qsTr("Hooks & Automation"),      badge: "H", badgeColor: "#64d2ff", keywords: "hooks scripts automation theme-set post-boot font-set battery-low post-update" },
        { id: "about",        title: qsTr("About"),                   badge: "i", badgeColor: "#8e8e93", keywords: "system os kernel cpu memory disk version omarchy computer" }
    ]

    readonly property var filteredPages: {
        const q = sidebarQuery.trim().toLowerCase()
        if (q === "") return pages
        const out = []
        for (let i = 0; i < pages.length; ++i) {
            const p = pages[i]
            if (p.title.toLowerCase().indexOf(q) !== -1 || p.keywords.indexOf(q) !== -1)
                out.push(p)
        }
        return out
    }

    readonly property var filteredShortcuts: {
        const list = backend.shortcuts
        const q = shortcutQuery.trim().toLowerCase()
        if (q === "") return list.slice(0, 80)
        const out = []
        for (let i = 0; i < list.length && out.length < 100; ++i) {
            const s = list[i]
            if (s.combo.toLowerCase().indexOf(q) !== -1
                || s.description.toLowerCase().indexOf(q) !== -1
                || s.action.toLowerCase().indexOf(q) !== -1)
                out.push(s)
        }
        return out
    }

    readonly property var visiblePlugins: {
        const list = backend.plugins
        if (showAllPlugins) return list
        const out = []
        for (let i = 0; i < list.length; ++i) {
            if (list[i].isWacos) out.push(list[i])
        }
        return out.length > 0 ? out : list
    }

    readonly property var hotcornerActions: backend.hotcornersState.allowedActions
        && backend.hotcornersState.allowedActions.length > 0
        ? backend.hotcornersState.allowedActions
        : ["mission-control", "notifications", "launchpad", "widgets-gallery", "spotlight", "control-center", "spaces", "app-switcher", "lock", "none"]

    function pageTitle(id) {
        for (let i = 0; i < pages.length; ++i) {
            if (pages[i].id === id) return pages[i].title
        }
        return qsTr("System Settings")
    }

    function pageIndex(id) {
        for (let i = 0; i < pages.length; ++i) {
            if (pages[i].id === id) return i
        }
        return 0
    }

    component AccentPill: Button {
        id: pillBtn
        property bool active: false
        highlighted: active
        Material.roundedScale: win.ctrlRadius
        contentItem: Label {
            text: pillBtn.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: pillBtn.highlighted ? theme.accentForeground : theme.foreground
            font.pixelSize: 12
            textFormat: Text.PlainText
        }
    }

    component Hairline: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: win.hairline
    }

    Shortcut { sequences: [StandardKey.Find]; onActivated: searchField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+R"; onActivated: backend.refreshSection(win.currentPage) }
    Shortcut { sequence: "F5"; onActivated: backend.refreshSection(win.currentPage) }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "F1"; onActivated: helpDialog.open() }
    Shortcut { sequence: "Ctrl+?"; onActivated: helpDialog.open() }
    Shortcut { sequence: "Escape"; enabled: searchField.activeFocus || shortcutFilterField.activeFocus || helpDialog.opened; onActivated: {
        if (helpDialog.opened) helpDialog.close()
        else if (shortcutFilterField.activeFocus) { shortcutFilterField.text = ""; shortcutFilterField.focus = false }
        else { searchField.text = ""; searchField.focus = false }
    }}

    // Quick page navigation shortcuts (also used by omarchy agent look app --keys)
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: win.currentPage = "appearance" }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: win.currentPage = "displays" }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: win.currentPage = "sound" }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: win.currentPage = "network" }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: win.currentPage = "bluetooth" }
    Shortcut { sequence: "6"; enabled: !win.typing; onActivated: win.currentPage = "power" }
    Shortcut { sequence: "7"; enabled: !win.typing; onActivated: win.currentPage = "keyboard" }
    Shortcut { sequence: "8"; enabled: !win.typing; onActivated: win.currentPage = "desktop" }
    Shortcut { sequence: "9"; enabled: !win.typing; onActivated: win.currentPage = "default-apps" }
    Shortcut { sequence: "0"; enabled: !win.typing; onActivated: win.currentPage = "updates" }
    Shortcut { sequence: "P"; enabled: !win.typing; onActivated: win.currentPage = "privacy" }
    Shortcut { sequence: "H"; enabled: !win.typing; onActivated: win.currentPage = "hooks" }
    Shortcut { sequence: "A"; enabled: !win.typing; onActivated: win.currentPage = "about" }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ---------------------------------------------------------------
            // macOS System Settings Sidebar
            // ---------------------------------------------------------------
            Rectangle {
                Layout.preferredWidth: 264
                Layout.fillHeight: true
                color: win.sidebarSurface

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: win.hairline
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 56
                        radius: win.cardRadius
                        color: win.glassSurface
                        border.color: win.hairline
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 17
                                color: theme.accent

                                Label {
                                    anchors.centerIn: parent
                                    text: (backend.systemInfo.hostname || "O").slice(0, 1).toUpperCase()
                                    color: theme.accentForeground
                                    font.pixelSize: 15
                                    font.bold: true
                                    textFormat: Text.PlainText
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label {
                                    Layout.fillWidth: true
                                    text: backend.systemInfo.hostname || qsTr("Computer")
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: qsTr("Omarchy & Desktop")
                                    font.pixelSize: 11
                                    color: win.subtleText
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }

                    TextField {
                        id: searchField
                        objectName: "searchField"
                        Layout.fillWidth: true
                        placeholderText: qsTr("Search")
                        text: win.sidebarQuery
                        onTextChanged: win.sidebarQuery = text
                        selectByMouse: true
                        Material.roundedScale: win.ctrlRadius
                    }

                    ListView {
                        id: sidebarList
                        objectName: "sidebarList"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 3
                        model: win.filteredPages

                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: 36
                            radius: win.ctrlRadius
                            color: win.currentPage === modelData.id
                                ? theme.accent
                                : (rowHover.hovered ? win.glassSurface : "transparent")

                            HoverHandler { id: rowHover }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: 6
                                    color: modelData.badgeColor

                                    Label {
                                        anchors.centerIn: parent
                                        text: modelData.badge
                                        color: "#ffffff"
                                        font.pixelSize: 11
                                        font.bold: true
                                        textFormat: Text.PlainText
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: win.currentPage === modelData.id ? theme.accentForeground : theme.foreground
                                    font.pixelSize: 13
                                    font.weight: win.currentPage === modelData.id ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: win.currentPage = modelData.id
                            }
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: win.filteredPages.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("No matching settings")
                        color: win.subtleText
                        font.pixelSize: 12
                    }
                }
            }

            // ---------------------------------------------------------------
            // Right Detail Area
            // ---------------------------------------------------------------
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 58
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: win.hairline
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 24
                        anchors.rightMargin: 24
                        spacing: 12

                        Label {
                            objectName: "pageTitle"
                            Layout.fillWidth: true
                            text: win.pageTitle(win.currentPage)
                            font.pixelSize: 20
                            font.bold: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        BusyIndicator {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            running: backend.busy
                            visible: backend.busy
                        }

                        Button {
                            text: qsTr("Refresh")
                            Material.roundedScale: win.ctrlRadius
                            onClicked: backend.refreshSection(win.currentPage)
                        }

                        Button {
                            text: qsTr("Shortcuts")
                            Material.roundedScale: win.ctrlRadius
                            onClicked: helpDialog.open()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    Layout.rightMargin: 24
                    Layout.topMargin: visible ? 12 : 0
                    Layout.preferredHeight: visible ? 38 : 0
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
                        spacing: 8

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

                StackLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentIndex: win.pageIndex(win.currentPage)

                    // 0. Appearance
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            // Theme card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: themeCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: themeCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Theme"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label { text: backend.currentTheme || qsTr("Unknown"); color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: backend.themes
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: modelData === backend.currentTheme
                                                onClicked: backend.setTheme(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Label { text: qsTr("Wallpaper"); font.pixelSize: 13 }
                                            Label { text: backend.currentWallpaper || qsTr("Unknown"); font.pixelSize: 11; color: win.subtleText; elide: Text.ElideRight; Layout.fillWidth: true; textFormat: Text.PlainText }
                                        }
                                        Button {
                                            text: qsTr("Next Wallpaper")
                                            enabled: backend.tools["omarchy-theme-bg-next"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.nextWallpaper()
                                        }
                                    }
                                }
                            }

                            // Typography & Icons card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: typeCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: typeCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Monospace Font"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label { text: backend.currentFont || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: backend.fonts
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: modelData === backend.currentFont
                                                onClicked: backend.setFont(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Icon Set"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label { text: backend.currentIconSet || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Repeater {
                                            model: backend.iconSets
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: modelData === backend.currentIconSet
                                                onClicked: backend.setIconSet(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Theme Sync"); font.pixelSize: 13 }
                                            Label { text: qsTr("Mirror theme changes across paired herdr machines"); font.pixelSize: 11; color: win.subtleText }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Switch {
                                            enabled: backend.tools["omarchy-toggle-theme-sync"]
                                            checked: backend.themeSyncEnabled
                                            onToggled: backend.toggleThemeSync()
                                        }
                                    }
                                }
                            }

                            // Shell glass & motion card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: glassCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: glassCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Menu bar style"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["opaque", "glassy", "none"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.barBackground === modelData
                                                onClicked: backend.setBarBackground(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Menu bar position"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["top", "bottom", "left", "right"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.barPosition === modelData
                                                onClicked: backend.setBarPosition(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Dock visibility"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["always", "first-app", "hidden", "off"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.dockVisibility === modelData
                                                onClicked: backend.setDockVisibility(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Dock background"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["auto", "glassy", "none"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.dockBackground === modelData
                                                onClicked: backend.setDockBackground(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Dock position"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["top", "bottom", "left", "right"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.dockPosition === modelData
                                                onClicked: backend.setDockPosition(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Window animations"); font.pixelSize: 13 }
                                            Label { text: qsTr("Toggle animations, blur, and shadows"); font.pixelSize: 11; color: win.subtleText }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Switch { checked: backend.animationsEnabled; onToggled: backend.setAnimationsEnabled(checked) }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Interface text size"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        SpinBox { from: 9; to: 20; value: backend.textSize; onValueModified: backend.setTextSize(value) }
                                        Label { text: qsTr("px"); color: win.subtleText; font.pixelSize: 12 }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Window corner radius"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Label { text: qsTr("%1 px (Hyprland)").arg(theme.radius); color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }
                                }
                            }

                            Item { Layout.preferredHeight: 16 }
                        }
                    }

                    // 1. Displays
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: brightCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: brightCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Brightness"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label {
                                            text: backend.brightnessAvailable ? qsTr("%1%").arg(backend.brightnessPercent) : qsTr("Unavailable")
                                            color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText
                                        }
                                    }

                                    Slider {
                                        Layout.fillWidth: true
                                        from: 5; to: 100; stepSize: 1
                                        enabled: backend.brightnessAvailable
                                        value: backend.brightnessPercent
                                        onMoved: backend.setBrightness(Math.round(value))
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Night Light"); font.pixelSize: 13 }
                                            Label {
                                                text: backend.nightlightEnabled
                                                    ? qsTr("Warm screen active (%1 K)").arg(backend.nightlightTemperature)
                                                    : qsTr("Off (%1 K)").arg(backend.nightlightTemperature)
                                                font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Switch {
                                            enabled: backend.tools["omarchy-toggle-nightlight"]
                                            checked: backend.nightlightEnabled
                                            onToggled: backend.toggleNightlight()
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Mirror Display"); font.pixelSize: 13 }
                                            Label { text: qsTr("Mirror internal display to external monitors"); font.pixelSize: 11; color: win.subtleText }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Button {
                                            text: qsTr("Toggle Mirror")
                                            enabled: backend.tools["omarchy-hyprland-monitor-internal-mirror"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleMirrorDisplay()
                                        }
                                    }
                                }
                            }

                            Label { text: qsTr("Connected displays"); font.pixelSize: 13; font.bold: true }

                            Repeater {
                                model: backend.monitors
                                delegate: Rectangle {
                                    id: monCard
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: monCol.implicitHeight + 28
                                    radius: win.cardRadius
                                    color: win.glassSurface
                                    border.color: modelData.focused ? theme.accent : win.hairline
                                    border.width: modelData.focused ? 1.5 : 1

                                    ColumnLayout {
                                        id: monCol
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label {
                                                text: modelData.name + "  —  " + (modelData.description || qsTr("Display"))
                                                font.pixelSize: 14; font.bold: true
                                                elide: Text.ElideRight; Layout.fillWidth: true; textFormat: Text.PlainText
                                            }
                                            Rectangle {
                                                visible: modelData.focused
                                                radius: 6; color: theme.accent
                                                Layout.preferredWidth: focusLbl.implicitWidth + 14
                                                Layout.preferredHeight: 22
                                                Label { id: focusLbl; anchors.centerIn: parent; text: qsTr("Focused"); color: theme.accentForeground; font.pixelSize: 11 }
                                            }
                                        }

                                        Label {
                                            text: qsTr("Resolution: %1x%2 @ %3 Hz  •  Scale: %4x  •  Rotation: %5°  •  Workspace: %6")
                                                .arg(modelData.width).arg(modelData.height)
                                                .arg(modelData.refreshRate).arg(modelData.scale)
                                                .arg((modelData.transform || 0) * 90)
                                                .arg(modelData.workspace)
                                            color: win.subtleText; font.pixelSize: 12; wrapMode: Text.Wrap
                                            Layout.fillWidth: true; textFormat: Text.PlainText
                                        }

                                        RowLayout {
                                            spacing: 6
                                            Button {
                                                text: qsTr("Scale −")
                                                enabled: backend.tools["omarchy-hyprland-monitor-scaling"]
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.adjustMonitorScale(modelData.name, "down")
                                            }
                                            Button {
                                                text: qsTr("Scale +")
                                                enabled: backend.tools["omarchy-hyprland-monitor-scaling"]
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.adjustMonitorScale(modelData.name, "up")
                                            }
                                            Item { Layout.fillWidth: true }
                                            Repeater {
                                                model: ["0", "90", "180", "270"]
                                                delegate: Button {
                                                    required property string modelData
                                                    text: modelData + "°"
                                                    enabled: backend.tools["omarchy-hyprland-monitor-rotate"]
                                                    Material.roundedScale: win.ctrlRadius
                                                    onClicked: backend.rotateMonitor(monCard.modelData.name, modelData)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Label {
                                visible: backend.monitors.length === 0
                                text: backend.tools["hyprctl"] ? qsTr("No monitors reported.") : qsTr("hyprctl is unavailable.")
                                color: win.subtleText
                            }
                        }
                    }

                    // 2. Sound
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: volCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: volCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Output volume"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label {
                                            text: backend.muted ? qsTr("Muted") : qsTr("%1%").arg(backend.volumePercent)
                                            color: backend.muted ? win.dangerColor : win.subtleText
                                            font.pixelSize: 12; textFormat: Text.PlainText
                                        }
                                        Button {
                                            text: backend.muted ? qsTr("Unmute") : qsTr("Mute")
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleMute()
                                        }
                                        Button {
                                            text: qsTr("Switch Output")
                                            enabled: backend.tools["omarchy-audio-output-switch"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.switchAudioOutput()
                                        }
                                    }

                                    Slider {
                                        Layout.fillWidth: true
                                        from: 0; to: 100; stepSize: 1
                                        enabled: backend.tools["wpctl"]
                                        value: Math.min(100, backend.volumePercent)
                                        onMoved: backend.setVolume(Math.round(value))
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Microphone input"); font.pixelSize: 13; font.bold: true }
                                            Label {
                                                text: backend.micMuted ? qsTr("Muted") : qsTr("Input level: %1%").arg(backend.micVolumePercent)
                                                color: backend.micMuted ? win.dangerColor : win.subtleText
                                                font.pixelSize: 11; textFormat: Text.PlainText
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Button {
                                            text: backend.micMuted ? qsTr("Unmute Mic") : qsTr("Mute Mic")
                                            enabled: backend.tools["omarchy-audio-input-mute"] || backend.tools["wpctl"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleMicMute()
                                        }
                                    }
                                }
                            }

                            Label { text: qsTr("Output devices"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: sinkCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: sinkCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    Repeater {
                                        model: backend.audioSinks
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 10

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Label {
                                                    text: modelData.name
                                                    font.pixelSize: 13; font.bold: modelData.isDefault
                                                    elide: Text.ElideRight; Layout.fillWidth: true; textFormat: Text.PlainText
                                                }
                                                Label {
                                                    text: qsTr("Sink #%1 • %2%").arg(modelData.id).arg(modelData.volume)
                                                    font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText
                                                }
                                            }

                                            AccentPill {
                                                text: modelData.isDefault ? qsTr("Active") : qsTr("Use")
                                                enabled: !modelData.isDefault
                                                active: modelData.isDefault
                                                onClicked: backend.setDefaultSink(modelData.id)
                                            }
                                        }
                                    }

                                    Label {
                                        visible: backend.audioSinks.length === 0
                                        text: backend.tools["wpctl"] ? qsTr("No audio output devices found.") : qsTr("wpctl is unavailable.")
                                        color: win.subtleText
                                    }
                                }
                            }
                        }
                    }

                    // 3. Network
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: netTopCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: netTopCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 12
                                        ColumnLayout {
                                            spacing: 2
                                            Label { text: qsTr("Wi-Fi"); font.pixelSize: 14; font.bold: true }
                                            Label {
                                                text: backend.tools["nmcli"]
                                                    ? (backend.networkStatus.label
                                                        ? qsTr("%1 • %2% signal").arg(backend.networkStatus.label).arg(backend.networkStatus.signal || "—")
                                                        : (backend.wifiEnabled ? qsTr("On") : qsTr("Off")))
                                                    : qsTr("nmcli is unavailable")
                                                font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Button {
                                            text: qsTr("Scan")
                                            enabled: backend.tools["nmcli"] && backend.wifiEnabled
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.scanWifi()
                                        }
                                        Switch {
                                            enabled: backend.tools["nmcli"]
                                            checked: backend.wifiEnabled
                                            onToggled: backend.setWifiEnabled(checked)
                                        }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        spacing: 8
                                        Button {
                                            text: qsTr("Speedtest (Terminal)")
                                            enabled: backend.tools["omarchy-network-speedtest"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.launchNetworkSpeedtest()
                                        }
                                        Button {
                                            text: qsTr("Captive Portal")
                                            enabled: backend.tools["omarchy-network-captive-portal"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.launchCaptivePortal()
                                        }
                                    }
                                }
                            }

                            Label { text: qsTr("Active connections"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: connCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: connCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8
                                    Repeater {
                                        model: backend.connections
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 1
                                                Label { text: modelData.name; font.pixelSize: 13; font.bold: true; textFormat: Text.PlainText }
                                                Label { text: modelData.type + " • " + modelData.device; font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText }
                                            }
                                            Button {
                                                text: qsTr("Disconnect")
                                                visible: modelData.device !== "lo"
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.disconnectDevice(modelData.device)
                                            }
                                        }
                                    }
                                    Label { visible: backend.connections.length === 0; text: qsTr("No active connections."); color: win.subtleText }
                                }
                            }

                            Label { text: qsTr("Nearby Wi-Fi networks"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: wifiCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: wifiCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8
                                    Repeater {
                                        model: backend.wifiNetworks
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 1
                                                Label { text: modelData.ssid; font.pixelSize: 13; font.bold: modelData.inUse; textFormat: Text.PlainText }
                                                Label {
                                                    text: qsTr("Signal: %1% • %2").arg(modelData.signal).arg(modelData.security)
                                                    font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText
                                                }
                                            }
                                            Button {
                                                text: modelData.inUse ? qsTr("Connected") : qsTr("Connect")
                                                enabled: !modelData.inUse
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.connectWifi(modelData.ssid)
                                            }
                                        }
                                    }
                                    Label { visible: backend.wifiNetworks.length === 0; text: qsTr("No Wi-Fi networks cached. Click Scan to refresh."); color: win.subtleText }
                                }
                            }
                        }
                    }

                    // 4. Bluetooth
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 62
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    ColumnLayout {
                                        spacing: 2
                                        Label { text: qsTr("Bluetooth"); font.pixelSize: 14; font.bold: true }
                                        Label {
                                            text: backend.tools["bluetoothctl"]
                                                ? (backend.bluetoothController || qsTr("Controller"))
                                                : qsTr("bluetoothctl is unavailable")
                                            font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    Switch {
                                        enabled: backend.tools["bluetoothctl"]
                                        checked: backend.bluetoothPowered
                                        onToggled: backend.setBluetoothPowered(checked)
                                    }
                                }
                            }

                            Label { text: qsTr("Paired devices"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: btCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: btCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8
                                    Repeater {
                                        model: backend.bluetoothDevices
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 1
                                                Label { text: modelData.name; font.pixelSize: 13; font.bold: modelData.connected; textFormat: Text.PlainText }
                                                Label { text: modelData.mac; font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText }
                                            }
                                            Button {
                                                text: modelData.connected ? qsTr("Disconnect") : qsTr("Connect")
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.toggleBluetoothDevice(modelData.mac, !modelData.connected)
                                            }
                                        }
                                    }
                                    Label { visible: backend.bluetoothDevices.length === 0; text: qsTr("No paired Bluetooth devices."); color: win.subtleText }
                                }
                            }
                        }
                    }

                    // 5. Power & Idle
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: batCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: batCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: backend.batteryPresent ? qsTr("Battery") : qsTr("Power Source"); font.pixelSize: 14; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Label {
                                            text: backend.batteryPresent
                                                ? qsTr("%1% • %2").arg(backend.batteryPercent).arg(backend.batteryState || qsTr("Unknown"))
                                                : (backend.acOnline ? qsTr("AC Power") : qsTr("No battery detected"))
                                            font.pixelSize: 13; textFormat: Text.PlainText
                                        }
                                    }

                                    ProgressBar { visible: backend.batteryPresent; Layout.fillWidth: true; from: 0; to: 100; value: backend.batteryPercent }

                                    Label {
                                        visible: backend.batteryPresent && (backend.batteryPower !== "" || backend.batteryHealth !== "")
                                        text: qsTr("Power draw: %1  •  Battery health: %2  •  AC: %3")
                                            .arg(backend.batteryPower || "—")
                                            .arg(backend.batteryHealth || "—")
                                            .arg(backend.acOnline ? qsTr("Connected") : qsTr("Unplugged"))
                                        color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: profCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: profCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    Label { text: qsTr("Power mode"); font.pixelSize: 13; font.bold: true }
                                    RowLayout {
                                        spacing: 8
                                        Repeater {
                                            model: backend.powerProfiles
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: modelData === backend.currentPowerProfile
                                                onClicked: backend.setPowerProfile(modelData)
                                            }
                                        }
                                    }
                                    Label { visible: backend.powerProfiles.length === 0; text: qsTr("omarchy-powerprofiles-list is unavailable."); color: win.subtleText }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: idleCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: idleCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    Label { text: qsTr("Idle, Screensaver & Suspend"); font.pixelSize: 13; font.bold: true }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        ColumnLayout {
                                            spacing: 1
                                            Label { text: qsTr("Allow Idle Lock & Screensaver"); font.pixelSize: 13 }
                                            Label { text: backend.idleAllowed ? qsTr("Normal idle behavior") : qsTr("Stay Awake active"); font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText }
                                        }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-idle"]; checked: backend.idleAllowed; onToggled: backend.toggleIdleAllowed() }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Screensaver available"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-screensaver"]; checked: backend.screensaverEnabled; onToggled: backend.toggleScreensaver() }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Suspend in system menu"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-suspend"]; checked: backend.suspendEnabled; onToggled: backend.toggleSuspend() }
                                    }

                                    Hairline {}

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10
                                        Label { text: qsTr("Screensaver delay (s)"); font.pixelSize: 12; color: win.subtleText }
                                        SpinBox { from: 0; to: 3600; stepSize: 30; editable: true; value: win.editScreensaverSec; onValueModified: win.editScreensaverSec = value }
                                        Label { text: qsTr("Lock delay (s)"); font.pixelSize: 12; color: win.subtleText }
                                        SpinBox { from: 0; to: 7200; stepSize: 30; editable: true; value: win.editLockSec; onValueModified: win.editLockSec = value }
                                        Item { Layout.fillWidth: true }
                                        AccentPill {
                                            text: qsTr("Save Timers")
                                            active: true
                                            onClicked: backend.saveIdleTimers(win.editScreensaverSec, win.editLockSec)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 6. Keyboard & Input
                    Item {
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: inputCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: inputCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Label { text: qsTr("Workspace layout"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Repeater {
                                            model: ["dwindle", "floating", "scrolling"]
                                            delegate: AccentPill {
                                                required property string modelData
                                                text: modelData
                                                active: backend.workspaceLayout === modelData
                                                onClicked: backend.setWorkspaceLayout(modelData)
                                            }
                                        }
                                    }

                                    Hairline {}

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Button {
                                            text: qsTr("Toggle Touchpad")
                                            enabled: backend.tools["omarchy-toggle-touchpad"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleTouchpad()
                                        }
                                        Button {
                                            text: qsTr("Toggle Touchscreen")
                                            enabled: backend.tools["omarchy-toggle-touchscreen"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleTouchscreen()
                                        }
                                        Button {
                                            text: qsTr("Toggle Window Gaps")
                                            enabled: backend.tools["omarchy-hyprland-window-gaps-toggle"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleWindowGaps()
                                        }
                                        Button {
                                            text: backend.fullscreenDesktop ? qsTr("Exit Fullscreen Desktop") : qsTr("Fullscreen Desktop")
                                            enabled: backend.tools["omarchy-toggle-fullscreen-desktop"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.toggleFullscreenDesktop()
                                        }
                                        Button {
                                            text: qsTr("Input Method Setup (Terminal)")
                                            enabled: backend.tools["omarchy-setup-input"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.launchInputSetup()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: kbCol.implicitHeight + 20
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: kbCol
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 4
                                    Label { text: qsTr("Keyboards"); font.pixelSize: 13; font.bold: true }
                                    Repeater {
                                        model: backend.keyboards
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Label { text: modelData.name; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText }
                                            Label { text: modelData.layout; font.pixelSize: 12; color: win.subtleText; textFormat: Text.PlainText }
                                        }
                                    }
                                    Label { visible: backend.keyboards.length === 0; text: qsTr("No keyboards reported."); color: win.subtleText; font.pixelSize: 12 }
                                }
                            }

                            TextField {
                                id: shortcutFilterField
                                Layout.fillWidth: true
                                placeholderText: qsTr("Filter shortcuts…")
                                text: win.shortcutQuery
                                onTextChanged: win.shortcutQuery = text
                                Material.roundedScale: win.ctrlRadius
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ListView {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    clip: true
                                    spacing: 6
                                    model: win.filteredShortcuts

                                    delegate: RowLayout {
                                        required property var modelData
                                        width: ListView.view.width
                                        spacing: 12

                                        Rectangle {
                                            Layout.preferredWidth: 210
                                            Layout.preferredHeight: 28
                                            radius: 6
                                            color: win.sidebarSurface
                                            border.color: win.hairline
                                            Label {
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                horizontalAlignment: Text.AlignHCenter
                                                text: modelData.combo
                                                font.pixelSize: 11; font.bold: true
                                                elide: Text.ElideRight; textFormat: Text.PlainText
                                            }
                                        }

                                        Label {
                                            Layout.fillWidth: true
                                            text: modelData.description
                                            font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.PlainText
                                        }
                                    }
                                }

                                Label {
                                    anchors.centerIn: parent
                                    visible: win.filteredShortcuts.length === 0
                                    text: qsTr("No shortcuts match your filter.")
                                    color: win.subtleText
                                }
                            }
                        }
                    }

                    // 7. Desktop, Dock & Plugins
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: barCtlCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: barCtlCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Top Menu Bar visible"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-bar"]; checked: backend.barVisible; onToggled: backend.toggleBarVisible() }
                                    }

                                    Hairline { visible: backend.widgetsState.available === true }

                                    RowLayout {
                                        visible: backend.widgetsState.available === true
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Label { text: qsTr("Desktop Widgets"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Button {
                                            text: backend.widgetsState.widgetsVisible ? qsTr("Hide Widgets") : qsTr("Show Widgets")
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.callWidgetsIpc("toggle")
                                        }
                                        Button {
                                            text: qsTr("Open Gallery")
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.callWidgetsIpc("openGallery")
                                        }
                                        Button {
                                            text: qsTr("Preset: Medium")
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.callWidgetsIpc("setPreset", "medium")
                                        }
                                    }

                                    Hairline { visible: backend.hotcornersState.available === true }

                                    ColumnLayout {
                                        visible: backend.hotcornersState.available === true
                                        Layout.fillWidth: true
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Hot Corners"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Switch {
                                                checked: backend.hotcornersState.active === true
                                                onToggled: backend.setHotcornersEnabled(checked)
                                            }
                                        }

                                        GridLayout {
                                            Layout.fillWidth: true
                                            columns: 2
                                            columnSpacing: 16
                                            rowSpacing: 8

                                            Repeater {
                                                model: [
                                                    { key: "topLeft", label: qsTr("Top Left") },
                                                    { key: "topRight", label: qsTr("Top Right") },
                                                    { key: "bottomLeft", label: qsTr("Bottom Left") },
                                                    { key: "bottomRight", label: qsTr("Bottom Right") }
                                                ]
                                                delegate: RowLayout {
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    spacing: 8
                                                    Label { text: modelData.label; Layout.preferredWidth: 90; font.pixelSize: 12; color: win.subtleText }
                                                    ComboBox {
                                                        Layout.fillWidth: true
                                                        model: win.hotcornerActions
                                                        currentIndex: Math.max(0, win.hotcornerActions.indexOf(
                                                            backend.hotcornersState.corners ? backend.hotcornersState.corners[modelData.key] : "none"))
                                                        onActivated: backend.setHotcornerAction(modelData.key, currentText)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: qsTr("Shell plugins & WacOS modules"); font.pixelSize: 13; font.bold: true }
                                Item { Layout.fillWidth: true }
                                CheckBox { text: qsTr("Show all plugins"); checked: win.showAllPlugins; onToggled: win.showAllPlugins = checked }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: plugCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: plugCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    Repeater {
                                        model: win.visiblePlugins
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 10
                                            ColumnLayout {
                                                Layout.fillWidth: true; spacing: 1
                                                Label {
                                                    text: modelData.name + "  (" + modelData.kind + ")"
                                                    font.pixelSize: 13; font.bold: modelData.isWacos
                                                    elide: Text.ElideRight; Layout.fillWidth: true; textFormat: Text.PlainText
                                                }
                                                Label { text: modelData.id + " • " + modelData.source; font.pixelSize: 11; color: win.subtleText; textFormat: Text.PlainText }
                                            }
                                            Switch { checked: modelData.enabled; onToggled: backend.setPluginEnabled(modelData.id, checked) }
                                        }
                                    }

                                    Label {
                                        visible: win.visiblePlugins.length === 0
                                        text: backend.tools["omarchy-plugin-list"] ? qsTr("No plugins reported.") : qsTr("omarchy-plugin-list is unavailable.")
                                        color: win.subtleText
                                    }
                                }
                            }
                        }
                    }

                    // 8. Default Apps
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: defCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: defCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    // Browser
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Web Browser"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Label { text: backend.defaultBrowser || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                        }
                                        Flow {
                                            Layout.fillWidth: true; spacing: 6
                                            Repeater {
                                                model: ["chromium", "chrome", "brave", "firefox", "zen", "edge"]
                                                delegate: AccentPill {
                                                    required property string modelData
                                                    text: modelData
                                                    active: backend.defaultBrowser === modelData
                                                    onClicked: backend.setDefaultBrowser(modelData)
                                                }
                                            }
                                        }
                                    }

                                    Hairline {}

                                    // Editor
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Code Editor"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Label { text: backend.defaultEditor || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                        }
                                        Flow {
                                            Layout.fillWidth: true; spacing: 6
                                            Repeater {
                                                model: ["plain", "code", "cursor", "zed", "subl", "helix", "vim", "nvim", "emacs"]
                                                delegate: AccentPill {
                                                    required property string modelData
                                                    text: modelData
                                                    active: backend.defaultEditor === modelData
                                                    onClicked: backend.setDefaultEditor(modelData)
                                                }
                                            }
                                        }
                                    }

                                    Hairline {}

                                    // Terminal
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Terminal"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Label { text: backend.defaultTerminal || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                        }
                                        Flow {
                                            Layout.fillWidth: true; spacing: 6
                                            Repeater {
                                                model: ["foot", "alacritty", "ghostty", "kitty"]
                                                delegate: AccentPill {
                                                    required property string modelData
                                                    text: modelData
                                                    active: backend.defaultTerminal === modelData
                                                    onClicked: backend.setDefaultTerminal(modelData)
                                                }
                                            }
                                        }
                                    }

                                    Hairline {}

                                    // Agent
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Coding Agent"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Label { text: backend.defaultAgent || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                        }
                                        Flow {
                                            Layout.fillWidth: true; spacing: 6
                                            Repeater {
                                                model: ["local", "pi", "omp", "opencode", "claude", "codex", "agy", "cursor-agent", "hermes"]
                                                delegate: AccentPill {
                                                    required property string modelData
                                                    text: modelData
                                                    active: backend.defaultAgent === modelData
                                                    onClicked: backend.setDefaultAgent(modelData)
                                                }
                                            }
                                        }
                                    }

                                    Hairline {}

                                    // Dictation
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 6
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Label { text: qsTr("Dictation Backend"); font.pixelSize: 13; font.bold: true }
                                            Item { Layout.fillWidth: true }
                                            Label { text: backend.defaultDictation || "—"; color: win.subtleText; font.pixelSize: 12; textFormat: Text.PlainText }
                                        }
                                        Flow {
                                            Layout.fillWidth: true; spacing: 6
                                            Repeater {
                                                model: ["hex", "superwhisper", "voxtype"]
                                                delegate: Button {
                                                    required property string modelData
                                                    text: qsTr("Setup %1").arg(modelData)
                                                    Material.roundedScale: win.ctrlRadius
                                                    onClicked: backend.launchDictationInstaller(modelData)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 9. Notifications & Privacy
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: privCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: privCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Do Not Disturb"); font.pixelSize: 13; font.bold: true }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-notification-silencing"]; checked: backend.dndEnabled; onToggled: backend.toggleDnd() }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Crash Capture Notifications"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-crash-capture"]; checked: backend.crashCaptureEnabled; onToggled: backend.toggleCrashCapture() }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Allow Idle Lock & Screensaver"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-idle"]; checked: backend.idleAllowed; onToggled: backend.toggleIdleAllowed() }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Screensaver available"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-screensaver"]; checked: backend.screensaverEnabled; onToggled: backend.toggleScreensaver() }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Theme Sync"); font.pixelSize: 13 }
                                        Item { Layout.fillWidth: true }
                                        Switch { enabled: backend.tools["omarchy-toggle-theme-sync"]; checked: backend.themeSyncEnabled; onToggled: backend.toggleThemeSync() }
                                    }
                                }
                            }

                            Label { text: qsTr("Security Setup (Interactive Terminal)"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: secCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: secCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    Label {
                                        Layout.fillWidth: true
                                        wrapMode: Text.Wrap
                                        text: qsTr("Security helpers require interactive authentication in a terminal. System Settings never runs sudo silently or modifies PAM directly.")
                                        font.pixelSize: 12; color: win.subtleText
                                    }

                                    Flow {
                                        Layout.fillWidth: true; spacing: 8
                                        Repeater {
                                            model: [
                                                { tool: "omarchy-setup-security-ssh-agent", label: qsTr("SSH Agent"), key: "sshAgent" },
                                                { tool: "omarchy-setup-security-sshd", label: qsTr("SSH Server"), key: "sshd" },
                                                { tool: "omarchy-setup-security-fido2", label: qsTr("FIDO2 Security Key"), key: "fido2" },
                                                { tool: "omarchy-setup-security-fingerprint", label: qsTr("Fingerprint"), key: "fingerprint" },
                                                { tool: "omarchy-setup-security-secure-boot", label: qsTr("Secure Boot"), key: "secureBoot" }
                                            ]
                                            delegate: Button {
                                                required property var modelData
                                                text: modelData.label
                                                enabled: backend.securitySummary[modelData.key] === true
                                                Material.roundedScale: win.ctrlRadius
                                                onClicked: backend.runSecuritySetupInTerminal(modelData.tool)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 10. System & Updates
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: updCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: updCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Omarchy Version"); font.pixelSize: 13; color: win.subtleText; Layout.preferredWidth: 140 }
                                        Label { text: backend.omarchyVersion || "—"; font.pixelSize: 13; font.bold: true; Layout.fillWidth: true; textFormat: Text.PlainText }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Channel"); font.pixelSize: 13; color: win.subtleText; Layout.preferredWidth: 140 }
                                        Label { text: backend.omarchyChannel || "—"; font.pixelSize: 13; Layout.fillWidth: true; textFormat: Text.PlainText }
                                    }
                                    Hairline { visible: backend.omarchyBranch !== "" }
                                    RowLayout {
                                        visible: backend.omarchyBranch !== ""
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Branch"); font.pixelSize: 13; color: win.subtleText; Layout.preferredWidth: 140 }
                                        Label { text: backend.omarchyBranch; font.pixelSize: 13; Layout.fillWidth: true; textFormat: Text.PlainText }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Label {
                                            Layout.fillWidth: true
                                            text: backend.updateCheckText || qsTr("Click Check Updates for a read-only update check.")
                                            font.pixelSize: 12; color: win.subtleText; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                        }
                                        Button {
                                            text: qsTr("Check Updates")
                                            enabled: backend.tools["omarchy-update-available"]
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.checkForUpdates()
                                        }
                                        AccentPill {
                                            text: qsTr("Open Update Terminal")
                                            active: true
                                            enabled: backend.tools["omarchy-update"]
                                            onClicked: backend.openUpdateTerminal()
                                        }
                                    }
                                }
                            }

                            Label { text: qsTr("Restart & Refresh Services"); font.pixelSize: 13; font.bold: true }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: svcCol.implicitHeight + 24
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                Flow {
                                    id: svcCol
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { tool: "omarchy-restart-shell", label: qsTr("Restart Shell") },
                                            { tool: "omarchy-restart-hyprctl", label: qsTr("Reload Hyprland") },
                                            { tool: "omarchy-restart-audio", label: qsTr("Restart Audio") },
                                            { tool: "omarchy-restart-bluetooth", label: qsTr("Restart Bluetooth") },
                                            { tool: "omarchy-restart-wifi", label: qsTr("Restart Wi-Fi") },
                                            { tool: "omarchy-restart-trackpad", label: qsTr("Restart Trackpad (Terminal)") },
                                            { tool: "omarchy-refresh-applications", label: qsTr("Refresh App Launchers") }
                                        ]
                                        delegate: Button {
                                            required property var modelData
                                            text: modelData.label
                                            enabled: backend.tools[modelData.tool] === true
                                            Material.roundedScale: win.ctrlRadius
                                            onClicked: backend.restartService(modelData.tool)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 11. Hooks & Automation
                    Item {
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 24
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: qsTr("Installed hook scripts (~/.config/omarchy/hooks)"); font.pixelSize: 13; font.bold: true; Layout.fillWidth: true }
                                Button {
                                    text: qsTr("Open Hooks Folder")
                                    enabled: backend.tools["xdg-open"]
                                    Material.roundedScale: win.ctrlRadius
                                    onClicked: backend.openHooksFolder()
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ListView {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    clip: true
                                    spacing: 6
                                    model: backend.hooks

                                    delegate: RowLayout {
                                        required property var modelData
                                        width: ListView.view.width
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 112
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: win.sidebarSurface
                                            border.color: win.hairline
                                            Label {
                                                anchors.centerIn: parent
                                                text: modelData.group
                                                font.pixelSize: 10; font.bold: true; textFormat: Text.PlainText
                                            }
                                        }

                                        Label {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            font.family: "monospace"
                                            font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.PlainText
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: statusLbl.implicitWidth + 14
                                            Layout.preferredHeight: 22
                                            radius: 6
                                            color: modelData.status === "active"
                                                ? Qt.rgba(win.successColor.r, win.successColor.g, win.successColor.b, 0.2)
                                                : (modelData.status === "sample"
                                                    ? Qt.rgba(win.subtleText.r, win.subtleText.g, win.subtleText.b, 0.16)
                                                    : Qt.rgba(win.warnColor.r, win.warnColor.g, win.warnColor.b, 0.2))
                                            Label {
                                                id: statusLbl
                                                anchors.centerIn: parent
                                                text: modelData.status
                                                font.pixelSize: 10; font.bold: true
                                                color: modelData.status === "active" ? win.successColor : (modelData.status === "sample" ? win.subtleText : win.warnColor)
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }
                                }

                                Label {
                                    anchors.centerIn: parent
                                    visible: backend.hooks.length === 0
                                    text: qsTr("No hook scripts found.")
                                    color: win.subtleText
                                }
                            }
                        }
                    }

                    // 12. About
                    ScrollView {
                        clip: true
                        contentWidth: availableWidth

                        ColumnLayout {
                            width: parent.width - 48
                            x: 24
                            y: 20
                            spacing: 14

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: aboutHero.implicitHeight + 36
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: aboutHero
                                    anchors.centerIn: parent
                                    width: parent.width - 32
                                    spacing: 6

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 64
                                        Layout.preferredHeight: 64
                                        radius: 16
                                        color: theme.accent
                                        Label { anchors.centerIn: parent; text: "O"; color: theme.accentForeground; font.pixelSize: 32; font.bold: true }
                                    }

                                    Label { Layout.alignment: Qt.AlignHCenter; text: backend.systemInfo.os || "Omarchy"; font.pixelSize: 22; font.bold: true; textFormat: Text.PlainText }
                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: (backend.omarchyVersion ? qsTr("Version %1").arg(backend.omarchyVersion) : "")
                                            + (backend.omarchyChannel ? " (" + backend.omarchyChannel + ")" : "")
                                        font.pixelSize: 12; color: win.subtleText; textFormat: Text.PlainText
                                    }
                                    Label { Layout.alignment: Qt.AlignHCenter; text: backend.systemInfo.hostname || ""; font.pixelSize: 12; color: win.subtleText; textFormat: Text.PlainText }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: specCol.implicitHeight + 28
                                radius: win.cardRadius
                                color: win.glassSurface
                                border.color: win.hairline

                                ColumnLayout {
                                    id: specCol
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Processor"); color: win.subtleText; Layout.preferredWidth: 120; font.pixelSize: 12 }
                                        Label { text: backend.systemInfo.cpu || "—"; Layout.fillWidth: true; font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.PlainText }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Memory"); color: win.subtleText; Layout.preferredWidth: 120; font.pixelSize: 12 }
                                        Label { text: (backend.systemInfo.memUsed || "—") + " / " + (backend.systemInfo.memTotal || "—"); Layout.fillWidth: true; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Storage"); color: win.subtleText; Layout.preferredWidth: 120; font.pixelSize: 12 }
                                        Label { text: (backend.systemInfo.diskUsed || "—") + " / " + (backend.systemInfo.diskTotal || "—") + " (" + (backend.systemInfo.fsType || "—") + ")"; Layout.fillWidth: true; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }
                                    Hairline {}
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label { text: qsTr("Kernel"); color: win.subtleText; Layout.preferredWidth: 120; font.pixelSize: 12 }
                                        Label { text: (backend.systemInfo.kernel || "—") + " (" + (backend.systemInfo.arch || "—") + ")"; Layout.fillWidth: true; font.pixelSize: 12; textFormat: Text.PlainText }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 12
                                Button { text: qsTr("Open Time Machine…"); Material.roundedScale: win.ctrlRadius; onClicked: backend.openCompanion("wacos-time-machine") }
                                Button { text: qsTr("Open Force Quit…"); Material.roundedScale: win.ctrlRadius; onClicked: backend.openCompanion("wacos-force-quit") }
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
        background: Rectangle { color: theme.background; border.color: win.hairline; radius: win.cardRadius }
        ColumnLayout {
            implicitWidth: 360
            spacing: 6
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            Label { text: qsTr("Ctrl+F — Search settings"); font.pixelSize: 13 }
            Label { text: qsTr("1–9, 0 — Jump to main sections"); font.pixelSize: 13 }
            Label { text: qsTr("P / H / A — Privacy, Hooks, About"); font.pixelSize: 13 }
            Label { text: qsTr("Ctrl+R / F5 — Refresh current section"); font.pixelSize: 13 }
            Label { text: qsTr("F1 / Ctrl+? — Show this dialog"); font.pixelSize: 13 }
            Label { text: qsTr("Escape — Clear filter or close dialog"); font.pixelSize: 13 }
            Label { text: qsTr("Ctrl+Q — Quit System Settings"); font.pixelSize: 13 }
        }
    }
}
