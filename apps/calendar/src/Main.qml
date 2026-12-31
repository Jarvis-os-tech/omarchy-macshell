import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1120
    height: 740
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    title: qsTr("Calendar")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color surfaceColor: theme.light ? Qt.darker(theme.background, 1.03) : Qt.lighter(theme.background, 1.18)
    readonly property color elevatedColor: theme.light ? Qt.darker(theme.background, 1.06) : Qt.lighter(theme.background, 1.32)
    readonly property color borderColor: theme.light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.11)
    readonly property color mutedText: theme.colors.muted || Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.58)
    readonly property int cornerRadius: theme.radius > 0 ? Math.min(10, theme.radius) : 6
    readonly property int smallRadius: theme.radius > 0 ? Math.min(6, theme.radius) : 4
    readonly property real hourHeight: 52
    readonly property bool typing: eventDialog.opened || calendarDialog.opened || icsDialog.opened
                                   || deleteConfirm.opened || searchField.activeFocus

    property bool sidebarOpen: true
    property string editingEventId: ""
    property string pendingDeleteId: ""
    property bool icsSaveMode: false

    function openNewEvent(isoDate, startHour) {
        editingEventId = ""
        eventTitleField.text = ""
        eventDateField.text = isoDate || backend.selectedDateIso
        const h = startHour !== undefined ? startHour : 9
        const h2 = Math.min(23, h + 1)
        eventStartField.text = (h < 10 ? "0" : "") + h + ":00"
        eventEndField.text = (h2 < 10 ? "0" : "") + h2 + ":00"
        eventAllDay.checked = false
        eventLocationField.text = ""
        eventNotesArea.text = ""
        eventCalendarBox.currentIndex = 0
        eventErrorLabel.text = ""
        eventDialog.open()
    }

    function openEditEvent(ev) {
        editingEventId = ev.id
        eventTitleField.text = ev.title
        eventDateField.text = ev.date
        eventStartField.text = ev.allDay ? "09:00" : ev.startTime
        eventEndField.text = ev.allDay ? "10:00" : ev.endTime
        eventAllDay.checked = ev.allDay
        eventLocationField.text = ev.location || ""
        eventNotesArea.text = ev.notes || ""
        let idx = 0
        for (let i = 0; i < backend.calendars.length; ++i) {
            if (backend.calendars[i].id === ev.calendarId) {
                idx = i
                break
            }
        }
        eventCalendarBox.currentIndex = idx
        eventErrorLabel.text = ""
        eventDialog.open()
    }

    function openIcs(saveMode) {
        icsSaveMode = saveMode
        icsPathField.text = saveMode ? backend.defaultExportPath : ""
        icsErrorLabel.text = ""
        icsDialog.open()
    }

    function weekdayHeaders() {
        const d = []
        const loc = Qt.locale()
        for (let i = 0; i < 7; ++i) {
            // Qt locale dayName: 1=Mon..7=Sun. Sunday-start order: 7,1,2,3,4,5,6.
            const qtDay = i === 0 ? 7 : i
            d.push(loc.dayName(qtDay, Locale.ShortFormat))
        }
        return d
    }

    Connections {
        target: backend
        function onFilePicked(path, saveMode) {
            if (saveMode === win.icsSaveMode && icsDialog.opened)
                icsPathField.text = path
        }
    }

    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: helpPopup.opened ? helpPopup.close() : helpPopup.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing; onActivated: Qt.quit() }
    Shortcut { sequence: "N"; enabled: !win.typing; onActivated: win.openNewEvent(backend.selectedDateIso, 9) }
    Shortcut { sequence: "T"; enabled: !win.typing; onActivated: backend.goToday() }
    Shortcut { sequence: "S"; enabled: !win.typing; onActivated: win.sidebarOpen = !win.sidebarOpen }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: backend.viewMode = 2 }
    Shortcut { sequence: "Left"; enabled: !win.typing; onActivated: backend.goPrevious() }
    Shortcut { sequence: "Right"; enabled: !win.typing; onActivated: backend.goNext() }
    Shortcut { sequence: "Ctrl+F"; onActivated: searchField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+N"; onActivated: win.openNewEvent(backend.selectedDateIso, 9) }
    Shortcut { sequence: "Escape"; enabled: searchField.activeFocus; onActivated: { backend.searchQuery = ""; searchField.focus = false } }

    Component.onCompleted: {
        dayScrollFlick.contentY = Math.max(0, 7 * win.hourHeight)
        weekScrollFlick.contentY = Math.max(0, 7 * win.hourHeight)
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Left macOS-style Calendar sidebar.
            Rectangle {
                id: sidebar
                objectName: "sidebar"
                Layout.preferredWidth: win.sidebarOpen ? 248 : 0
                Layout.fillHeight: true
                visible: win.sidebarOpen
                color: win.surfaceColor

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    // Mini-month header.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Label {
                            Layout.fillWidth: true
                            text: (translator.language, backend.miniMonthTitle)
                            textFormat: Text.PlainText
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        ToolButton {
                            implicitWidth: 26
                            implicitHeight: 26
                            text: "\u2039"
                            font.pixelSize: 16
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.miniPrevMonth()
                        }
                        ToolButton {
                            implicitWidth: 26
                            implicitHeight: 26
                            text: "\u203A"
                            font.pixelSize: 16
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.miniNextMonth()
                        }
                    }

                    // Mini-month weekday strip.
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 0
                        rowSpacing: 0

                        Repeater {
                            model: (translator.language, win.weekdayHeaders())
                            delegate: Label {
                                required property string modelData
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.substring(0, 2)
                                textFormat: Text.PlainText
                                font.pixelSize: 10
                                font.bold: true
                                color: win.mutedText
                            }
                        }
                    }

                    // Mini-month 6x7 days.
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 2
                        rowSpacing: 2

                        Repeater {
                            model: backend.miniMonthDays
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                radius: 13
                                color: modelData.isToday
                                       ? theme.accent
                                       : (modelData.isSelected
                                          ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22)
                                          : (miniMouse.containsMouse ? win.elevatedColor : "transparent"))

                                Label {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: modelData.hasEvent ? -2 : 0
                                    text: String(modelData.day)
                                    textFormat: Text.PlainText
                                    font.pixelSize: 11
                                    font.bold: modelData.isToday || modelData.isSelected
                                    color: modelData.isToday
                                           ? theme.accentForeground
                                           : (modelData.inMonth ? theme.foreground : win.mutedText)
                                }

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 3
                                    width: 3
                                    height: 3
                                    radius: 1.5
                                    visible: modelData.hasEvent
                                    color: modelData.isToday ? theme.accentForeground : theme.accent
                                }

                                MouseArea {
                                    id: miniMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: backend.selectDate(modelData.date)
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: win.borderColor
                    }

                    // Local calendars section header.
                    RowLayout {
                        Layout.fillWidth: true

                        Label {
                            Layout.fillWidth: true
                            text: qsTr("Calendars")
                            font.pixelSize: 11
                            font.bold: true
                            color: win.mutedText
                        }

                        ToolButton {
                            objectName: "addCalendarButton"
                            implicitWidth: 24
                            implicitHeight: 24
                            text: "+"
                            font.pixelSize: 15
                            focusPolicy: Qt.NoFocus
                            onClicked: {
                                calNameField.text = ""
                                calColorPicker.selectedColor = backend.calendarPalette[backend.calendars.length % backend.calendarPalette.length]
                                calendarDialog.open()
                            }
                        }
                    }

                    ListView {
                        id: calendarList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: backend.calendars

                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: 32
                            radius: win.smallRadius
                            color: calRowMouse.containsMouse ? win.elevatedColor : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 4
                                spacing: 8

                                Rectangle {
                                    width: 14
                                    height: 14
                                    radius: 4
                                    color: modelData.visible ? modelData.color : "transparent"
                                    border.color: modelData.color
                                    border.width: 2

                                    Label {
                                        anchors.centerIn: parent
                                        visible: modelData.visible
                                        text: "\u2713"
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: "white"
                                    }
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    textFormat: Text.PlainText
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    opacity: modelData.visible ? 1.0 : 0.55
                                }

                                ToolButton {
                                    visible: backend.calendars.length > 1 && calRowMouse.containsMouse
                                    implicitWidth: 22
                                    implicitHeight: 22
                                    text: "\u00D7"
                                    font.pixelSize: 13
                                    focusPolicy: Qt.NoFocus
                                    onClicked: backend.deleteCalendar(modelData.id)
                                }
                            }

                            MouseArea {
                                id: calRowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                z: -1
                                onClicked: backend.toggleCalendar(modelData.id)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: win.borderColor
                    }

                    // .ics import / export quick buttons.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Button {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            text: qsTr("Import .ics")
                            font.pixelSize: 11
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: win.openIcs(false)
                        }

                        Button {
                            Layout.fillWidth: true
                            implicitHeight: 32
                            text: qsTr("Export .ics")
                            font.pixelSize: 11
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: win.openIcs(true)
                        }
                    }
                }

                // Right hairline separator.
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: win.borderColor
                }
            }

            // Main content column.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Top toolbar.
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    color: theme.background

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        ToolButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            text: "\u2630"
                            font.pixelSize: 14
                            focusPolicy: Qt.NoFocus
                            onClicked: win.sidebarOpen = !win.sidebarOpen
                        }

                        Button {
                            objectName: "todayButton"
                            implicitHeight: 30
                            topPadding: 4
                            bottomPadding: 4
                            leftPadding: 12
                            rightPadding: 12
                            text: qsTr("Today")
                            font.pixelSize: 12
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.goToday()
                        }

                        ToolButton {
                            implicitWidth: 28
                            implicitHeight: 28
                            text: "\u2039"
                            font.pixelSize: 18
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.goPrevious()
                        }

                        ToolButton {
                            implicitWidth: 28
                            implicitHeight: 28
                            text: "\u203A"
                            font.pixelSize: 18
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.goNext()
                        }

                        Label {
                            objectName: "headerTitle"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 120
                            text: (translator.language, backend.headerTitle)
                            textFormat: Text.PlainText
                            font.pixelSize: 16
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        // Segmented Day / Week / Month switcher.
                        Rectangle {
                            Layout.preferredHeight: 30
                            Layout.preferredWidth: 176
                            radius: win.smallRadius
                            color: win.surfaceColor
                            border.color: win.borderColor

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 2
                                spacing: 2

                                Repeater {
                                    model: [qsTr("Day"), qsTr("Week"), qsTr("Month")]
                                    delegate: Rectangle {
                                        required property int index
                                        required property string modelData
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: Math.max(2, win.smallRadius - 2)
                                        color: backend.viewMode === index ? theme.accent : "transparent"

                                        Label {
                                            anchors.centerIn: parent
                                            text: modelData
                                            textFormat: Text.PlainText
                                            font.pixelSize: 12
                                            font.bold: backend.viewMode === index
                                            color: backend.viewMode === index ? theme.accentForeground : theme.foreground
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: backend.viewMode = index
                                        }
                                    }
                                }
                            }
                        }

                        // Search bar.
                        TextField {
                            id: searchField
                            objectName: "searchField"
                            Layout.preferredWidth: 152
                            Layout.preferredHeight: 34
                            font.pixelSize: 12
                            placeholderText: qsTr("Search events")
                            text: backend.searchQuery
                            onTextChanged: backend.searchQuery = text
                            selectByMouse: true
                            Material.roundedScale: theme.radius
                        }

                        // Primary + button.
                        Button {
                            id: newEventBtn
                            objectName: "newEventButton"
                            implicitHeight: 32
                            implicitWidth: 36
                            text: "+"
                            highlighted: true
                            font.pixelSize: 18
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: win.openNewEvent(backend.selectedDateIso, 9)
                            contentItem: Label {
                                text: newEventBtn.text
                                font: newEventBtn.font
                                color: theme.accentForeground
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        ToolButton {
                            implicitWidth: 30
                            implicitHeight: 30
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

                // Inline status toast bar (auto-clear button).
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: backend.statusMessage.length > 0 ? 32 : 0
                    visible: backend.statusMessage.length > 0
                    color: backend.statusIsError
                           ? Qt.rgba(0.95, 0.28, 0.25, 0.16)
                           : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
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
                            implicitWidth: 24
                            implicitHeight: 24
                            text: "\u00D7"
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.clearStatus()
                        }
                    }
                }

                // Live search results pane when search query is active.
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: backend.searchQuery.trim().length > 0
                    color: theme.background

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true

                            Label {
                                Layout.fillWidth: true
                                text: qsTr("%Ln matching events", "", backend.searchResults.length)
                                font.pixelSize: 14
                                font.bold: true
                            }

                            Button {
                                text: qsTr("Clear search")
                                implicitHeight: 28
                                font.pixelSize: 11
                                Material.roundedScale: theme.radius
                                focusPolicy: Qt.NoFocus
                                onClicked: {
                                    backend.searchQuery = ""
                                    searchField.focus = false
                                }
                            }
                        }

                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: backend.searchResults

                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width
                                height: 58
                                radius: win.smallRadius
                                color: win.surfaceColor
                                border.color: win.borderColor

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 10

                                    Rectangle {
                                        width: 4
                                        Layout.fillHeight: true
                                        radius: 2
                                        color: modelData.color
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Label {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            textFormat: Text.PlainText
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        Label {
                                            Layout.fillWidth: true
                                            text: modelData.displayDate + "  \u2022  " + modelData.timeLabel
                                                  + (modelData.location ? "  \u2022  " + modelData.location : "")
                                            textFormat: Text.PlainText
                                            font.pixelSize: 11
                                            color: win.mutedText
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Label {
                                        text: modelData.calendarName
                                        textFormat: Text.PlainText
                                        font.pixelSize: 11
                                        color: modelData.color
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        backend.selectDate(modelData.date)
                                        win.openEditEvent(modelData)
                                    }
                                }
                            }
                        }

                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            visible: backend.searchResults.length === 0
                            text: qsTr("No matching events")
                            color: win.mutedText
                        }
                    }
                }

                // Primary calendar views stack (Day / Week / Month).
                StackLayout {
                    id: viewStack
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: backend.searchQuery.trim().length === 0
                    currentIndex: backend.viewMode

                    // ── Page 0: DAY VIEW ───────────────────────────────────────
                    Item {
                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // All-day strip.
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: backend.dayAllDayEvents.length > 0 ? 38 : 0
                                visible: backend.dayAllDayEvents.length > 0
                                color: win.surfaceColor

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 6

                                    Label {
                                        text: qsTr("All Day")
                                        font.pixelSize: 11
                                        color: win.mutedText
                                    }

                                    Repeater {
                                        model: backend.dayAllDayEvents
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.preferredHeight: 24
                                            Layout.preferredWidth: Math.min(200, allDayLbl.implicitWidth + 18)
                                            radius: 4
                                            color: modelData.color

                                            Label {
                                                id: allDayLbl
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                text: modelData.title
                                                textFormat: Text.PlainText
                                                font.pixelSize: 11
                                                font.bold: true
                                                color: "white"
                                                elide: Text.ElideRight
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: win.openEditEvent(modelData)
                                            }
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                }
                            }

                            Flickable {
                                id: dayScrollFlick
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: width
                                contentHeight: 24 * win.hourHeight

                                Item {
                                    width: dayScrollFlick.width
                                    height: 24 * win.hourHeight

                                    // Hour rows.
                                    Repeater {
                                        model: backend.hours
                                        delegate: Item {
                                            required property var modelData
                                            y: modelData.hour * win.hourHeight
                                            width: dayScrollFlick.width
                                            height: win.hourHeight

                                            Label {
                                                x: 10
                                                y: -7
                                                width: 48
                                                horizontalAlignment: Text.AlignRight
                                                text: modelData.label
                                                textFormat: Text.PlainText
                                                font.pixelSize: 10
                                                color: win.mutedText
                                            }

                                            Rectangle {
                                                x: 68
                                                y: 0
                                                width: parent.width - 80
                                                height: 1
                                                color: win.borderColor
                                            }

                                            MouseArea {
                                                x: 68
                                                width: parent.width - 80
                                                height: parent.height
                                                onDoubleClicked: win.openNewEvent(backend.selectedDateIso, modelData.hour)
                                            }
                                        }
                                    }

                                    // Day event blocks.
                                    Repeater {
                                        model: backend.dayEvents
                                        delegate: Rectangle {
                                            required property var modelData
                                            x: 72
                                            y: (modelData.startMinute / 60.0) * win.hourHeight + 1
                                            width: dayScrollFlick.width - 88
                                            height: Math.max(26, (modelData.durationMinutes / 60.0) * win.hourHeight - 2)
                                            radius: win.smallRadius
                                            color: Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.24)
                                            border.color: modelData.color
                                            border.width: 1

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: 4
                                                radius: 2
                                                color: modelData.color
                                            }

                                            ColumnLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 8
                                                anchors.topMargin: 4
                                                anchors.bottomMargin: 4
                                                spacing: 1

                                                Label {
                                                    Layout.fillWidth: true
                                                    text: modelData.title
                                                    textFormat: Text.PlainText
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    visible: parent.height > 34
                                                    text: modelData.timeLabel + (modelData.location ? " \u2022 " + modelData.location : "")
                                                    textFormat: Text.PlainText
                                                    font.pixelSize: 11
                                                    color: win.mutedText
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: win.openEditEvent(modelData)
                                            }
                                        }
                                    }

                                    // Current time line.
                                    Rectangle {
                                        x: 64
                                        y: (backend.currentMinuteOfDay / 60.0) * win.hourHeight
                                        width: dayScrollFlick.width - 76
                                        height: 2
                                        color: "#ff453a"
                                    }
                                }
                            }
                        }
                    }

                    // ── Page 1: WEEK VIEW ──────────────────────────────────────
                    Item {
                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // Day column headers.
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 58
                                color: win.surfaceColor

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Item { Layout.preferredWidth: 56 }

                                    Repeater {
                                        model: backend.weekDays
                                        delegate: Item {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            ColumnLayout {
                                                anchors.centerIn: parent
                                                spacing: 2

                                                Label {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: modelData.dayShort
                                                    textFormat: Text.PlainText
                                                    font.pixelSize: 10
                                                    font.bold: true
                                                    color: modelData.isToday ? theme.accent : win.mutedText
                                                }

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    width: 28
                                                    height: 28
                                                    radius: 14
                                                    color: modelData.isToday ? theme.accent : "transparent"

                                                    Label {
                                                        anchors.centerIn: parent
                                                        text: String(modelData.dayNumber)
                                                        textFormat: Text.PlainText
                                                        font.pixelSize: 14
                                                        font.bold: modelData.isToday || modelData.isSelected
                                                        color: modelData.isToday ? theme.accentForeground : theme.foreground
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: backend.selectDate(modelData.date)
                                            }
                                        }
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

                            Flickable {
                                id: weekScrollFlick
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                contentWidth: width
                                contentHeight: 24 * win.hourHeight

                                Item {
                                    width: weekScrollFlick.width
                                    height: 24 * win.hourHeight
                                    readonly property real colWidth: Math.max(40, (width - 56) / 7.0)

                                    // Hour labels and horizontal lines.
                                    Repeater {
                                        model: backend.hours
                                        delegate: Item {
                                            required property var modelData
                                            y: modelData.hour * win.hourHeight
                                            width: weekScrollFlick.width
                                            height: win.hourHeight

                                            Label {
                                                x: 6
                                                y: -7
                                                width: 44
                                                horizontalAlignment: Text.AlignRight
                                                text: modelData.label
                                                textFormat: Text.PlainText
                                                font.pixelSize: 10
                                                color: win.mutedText
                                            }

                                            Rectangle {
                                                x: 56
                                                y: 0
                                                width: parent.width - 56
                                                height: 1
                                                color: win.borderColor
                                            }
                                        }
                                    }

                                    // 7 vertical columns with events.
                                    Repeater {
                                        model: backend.weekDays
                                        delegate: Item {
                                            id: weekCol
                                            required property int index
                                            required property var modelData
                                            x: 56 + index * ((weekScrollFlick.width - 56) / 7.0)
                                            width: (weekScrollFlick.width - 56) / 7.0
                                            height: 24 * win.hourHeight

                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.top: parent.top
                                                anchors.bottom: parent.bottom
                                                width: 1
                                                color: win.borderColor
                                            }

                                            // Click empty area to add event.
                                            MouseArea {
                                                anchors.fill: parent
                                                onDoubleClicked: function(mouse) {
                                                    const hr = Math.max(0, Math.min(23, Math.floor(mouse.y / win.hourHeight)))
                                                    win.openNewEvent(weekCol.modelData.date, hr)
                                                }
                                            }

                                            // Events inside column.
                                            Repeater {
                                                model: weekCol.modelData.events
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    x: 3
                                                    y: (modelData.startMinute / 60.0) * win.hourHeight + 1
                                                    width: weekCol.width - 6
                                                    height: Math.max(24, (modelData.durationMinutes / 60.0) * win.hourHeight - 2)
                                                    radius: 4
                                                    color: Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.25)
                                                    border.color: modelData.color
                                                    border.width: 1
                                                    clip: true

                                                    ColumnLayout {
                                                        anchors.fill: parent
                                                        anchors.margins: 4
                                                        spacing: 0

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: modelData.title
                                                            textFormat: Text.PlainText
                                                            font.pixelSize: 11
                                                            font.bold: true
                                                            elide: Text.ElideRight
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            visible: parent.height > 28
                                                            text: modelData.startTime
                                                            textFormat: Text.PlainText
                                                            font.pixelSize: 9
                                                            color: win.mutedText
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        onClicked: win.openEditEvent(modelData)
                                                    }
                                                }
                                            }

                                            // Current time line on today's column.
                                            Rectangle {
                                                visible: weekCol.modelData.isToday
                                                x: 0
                                                y: (backend.currentMinuteOfDay / 60.0) * win.hourHeight
                                                width: weekCol.width
                                                height: 2
                                                color: "#ff453a"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── Page 2: MONTH VIEW (default) ───────────────────────────
                    Item {
                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // Weekday header row.
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                spacing: 0

                                Repeater {
                                    model: (translator.language, win.weekdayHeaders())
                                    delegate: Label {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: modelData
                                        textFormat: Text.PlainText
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: win.mutedText
                                    }
                                }
                            }

                            // 6x7 day grid.
                            GridLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                columns: 7
                                rows: 6
                                columnSpacing: 0
                                rowSpacing: 0

                                Repeater {
                                    model: backend.monthGridDays
                                    delegate: Rectangle {
                                        id: cell
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        color: modelData.isSelected
                                               ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.08)
                                               : (modelData.inMonth ? theme.background : win.surfaceColor)
                                        border.color: win.borderColor
                                        border.width: 0.5
                                        clip: true

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: backend.selectDate(cell.modelData.date)
                                            onDoubleClicked: win.openNewEvent(cell.modelData.date, 9)
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 4
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true

                                                Item { Layout.fillWidth: true }

                                                Rectangle {
                                                    width: cell.modelData.isToday ? 22 : Math.max(20, dayNumLabel.implicitWidth + 4)
                                                    height: 22
                                                    radius: 11
                                                    color: cell.modelData.isToday ? theme.accent : "transparent"

                                                    Label {
                                                        id: dayNumLabel
                                                        anchors.centerIn: parent
                                                        text: cell.modelData.day === 1
                                                              ? cell.modelData.day + " " + cell.modelData.monthShort
                                                              : String(cell.modelData.day)
                                                        textFormat: Text.PlainText
                                                        font.pixelSize: 11
                                                        font.bold: cell.modelData.isToday || cell.modelData.day === 1
                                                        color: cell.modelData.isToday
                                                               ? theme.accentForeground
                                                               : (cell.modelData.inMonth ? theme.foreground : win.mutedText)
                                                    }
                                                }
                                            }

                                            // Up to 3 event pills per cell.
                                            Repeater {
                                                model: cell.modelData.events.slice(0, 3)
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 19
                                                    radius: 4
                                                    color: modelData.allDay
                                                           ? modelData.color
                                                           : Qt.rgba(Qt.color(modelData.color).r, Qt.color(modelData.color).g, Qt.color(modelData.color).b, 0.22)

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 5
                                                        anchors.rightMargin: 4
                                                        spacing: 4

                                                        Rectangle {
                                                            visible: !modelData.allDay
                                                            width: 5
                                                            height: 5
                                                            radius: 2.5
                                                            color: modelData.color
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: modelData.title
                                                            textFormat: Text.PlainText
                                                            font.pixelSize: 10
                                                            font.bold: modelData.allDay
                                                            color: modelData.allDay ? "white" : theme.foreground
                                                            elide: Text.ElideRight
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        onClicked: win.openEditEvent(modelData)
                                                    }
                                                }
                                            }

                                            Label {
                                                visible: cell.modelData.overflowCount > 0
                                                text: qsTr("+%1 more").arg(cell.modelData.overflowCount)
                                                textFormat: Text.PlainText
                                                font.pixelSize: 10
                                                color: win.mutedText
                                            }

                                            Item { Layout.fillHeight: true }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Event Create / Edit Dialog ─────────────────────────────────────────────
    Dialog {
        id: eventDialog
        objectName: "eventDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        title: win.editingEventId.length > 0 ? qsTr("Edit Event") : qsTr("New Event")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onOpened: eventTitleField.forceActiveFocus()

        Item {
            implicitWidth: 380
            implicitHeight: eventCol.implicitHeight

            ColumnLayout {
                id: eventCol
                anchors.fill: parent
                spacing: 10
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

            TextField {
                id: eventTitleField
                objectName: "eventTitleField"
                Layout.fillWidth: true
                placeholderText: qsTr("Title")
                selectByMouse: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Label {
                    text: qsTr("Calendar")
                    font.pixelSize: 12
                    color: win.mutedText
                }

                ComboBox {
                    id: eventCalendarBox
                    Layout.fillWidth: true
                    model: backend.calendars
                    textRole: "name"
                    valueRole: "id"
                }

                CheckBox {
                    id: eventAllDay
                    text: qsTr("All Day")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextField {
                    id: eventDateField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Date (YYYY-MM-DD)")
                    selectByMouse: true
                }

                TextField {
                    id: eventStartField
                    Layout.preferredWidth: 86
                    enabled: !eventAllDay.checked
                    placeholderText: qsTr("Start")
                    selectByMouse: true
                }

                TextField {
                    id: eventEndField
                    Layout.preferredWidth: 86
                    enabled: !eventAllDay.checked
                    placeholderText: qsTr("End")
                    selectByMouse: true
                }
            }

            TextField {
                id: eventLocationField
                Layout.fillWidth: true
                placeholderText: qsTr("Location")
                selectByMouse: true
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: 84

                TextArea {
                    id: eventNotesArea
                    placeholderText: qsTr("Notes")
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                }
            }

            Label {
                id: eventErrorLabel
                Layout.fillWidth: true
                visible: text.length > 0
                textFormat: Text.PlainText
                font.pixelSize: 11
                color: theme.colors.red || "#ff6b6b"
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Button {
                    visible: win.editingEventId.length > 0
                    text: qsTr("Delete")
                    Material.roundedScale: theme.radius
                    onClicked: {
                        win.pendingDeleteId = win.editingEventId
                        eventDialog.close()
                        deleteConfirm.open()
                    }
                }

                Item { Layout.fillWidth: true }

                Button {
                    text: qsTr("Cancel")
                    Material.roundedScale: theme.radius
                    onClicked: eventDialog.close()
                }

                Button {
                    id: saveEventBtn
                    objectName: "saveEventButton"
                    text: qsTr("Save")
                    highlighted: true
                    Material.roundedScale: theme.radius
                    contentItem: Label {
                        text: saveEventBtn.text
                        font: saveEventBtn.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: {
                        const cal = backend.calendars[eventCalendarBox.currentIndex]
                        const calId = cal ? cal.id : ""
                        let ok = false
                        if (win.editingEventId.length > 0) {
                            ok = backend.updateEvent(win.editingEventId, calId, eventTitleField.text,
                                                     eventDateField.text, eventStartField.text, eventEndField.text,
                                                     eventAllDay.checked, eventLocationField.text, eventNotesArea.text)
                        } else {
                            ok = backend.createEvent(calId, eventTitleField.text, eventDateField.text,
                                                     eventStartField.text, eventEndField.text,
                                                     eventAllDay.checked, eventLocationField.text, eventNotesArea.text).length > 0
                        }
                        if (ok)
                            eventDialog.close()
                        else
                            eventErrorLabel.text = backend.statusMessage
                    }
                }
            }
            }
        }
    }

    // ── Add Local Calendar Dialog ──────────────────────────────────────────────
    Dialog {
        id: calendarDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("New Calendar")
        Material.roundedScale: theme.radius
        standardButtons: Dialog.Ok | Dialog.Cancel
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onOpened: calNameField.forceActiveFocus()
        onAccepted: backend.addCalendar(calNameField.text, calColorPicker.selectedColor)

        Item {
            implicitWidth: 300
            implicitHeight: calCol.implicitHeight

            ColumnLayout {
                id: calCol
                anchors.fill: parent
                spacing: 12
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

                TextField {
                    id: calNameField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Calendar name")
                    onAccepted: calendarDialog.accept()
                }

                RowLayout {
                    id: calColorPicker
                    property string selectedColor: "#0A84FF"
                    spacing: 8

                    Repeater {
                        model: backend.calendarPalette
                        delegate: Rectangle {
                            required property string modelData
                            width: 24
                            height: 24
                            radius: 12
                            color: modelData
                            border.width: calColorPicker.selectedColor === modelData ? 3 : 0
                            border.color: theme.foreground

                            MouseArea {
                                anchors.fill: parent
                                onClicked: calColorPicker.selectedColor = modelData
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Delete Event Confirmation Dialog ───────────────────────────────────────
    Dialog {
        id: deleteConfirm
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Delete Event")
        standardButtons: Dialog.Yes | Dialog.Cancel
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onAccepted: {
            if (win.pendingDeleteId.length > 0)
                backend.deleteEvent(win.pendingDeleteId)
            win.pendingDeleteId = ""
        }

        Label {
            width: 300
            text: qsTr("Remove this event from your local calendar?")
            wrapMode: Text.Wrap
        }
    }

    // ── Import / Export .ics Dialog ────────────────────────────────────────────
    Dialog {
        id: icsDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        title: win.icsSaveMode ? qsTr("Export Calendar (.ics)") : qsTr("Import Calendar (.ics)")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.color: win.borderColor
            radius: win.cornerRadius
        }
        onOpened: icsPathField.forceActiveFocus()

        Item {
            implicitWidth: 400
            implicitHeight: icsCol.implicitHeight

            ColumnLayout {
                id: icsCol
                anchors.fill: parent
                spacing: 10
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                TextField {
                    id: icsPathField
                    Layout.fillWidth: true
                    placeholderText: qsTr("Path to .ics file")
                    selectByMouse: true
                }

                Button {
                    text: qsTr("Browse")
                    Material.roundedScale: theme.radius
                    onClicked: backend.browseForIcs(win.icsSaveMode)
                }
            }

            Label {
                id: icsErrorLabel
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
                    onClicked: icsDialog.close()
                }

                Button {
                    id: icsConfirmBtn
                    text: win.icsSaveMode ? qsTr("Export") : qsTr("Import")
                    highlighted: true
                    Material.roundedScale: theme.radius
                    contentItem: Label {
                        text: icsConfirmBtn.text
                        font: icsConfirmBtn.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: {
                        let ok = false
                        if (win.icsSaveMode)
                            ok = backend.exportIcsFile(icsPathField.text)
                        else
                            ok = backend.importIcsFile(icsPathField.text) > 0
                        if (ok)
                            icsDialog.close()
                        else
                            icsErrorLabel.text = backend.statusMessage
                    }
                }
            }
            }
        }
    }

    // ── Shortcuts Overlay ──────────────────────────────────────────────────────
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
                    { keys: "N / Ctrl+N", action: qsTr("New event") },
                    { keys: "T", action: qsTr("Go to today") },
                    { keys: "1 / 2 / 3", action: qsTr("Switch Day, Week, or Month view") },
                    { keys: "Left / Right", action: qsTr("Previous or next period") },
                    { keys: "S", action: qsTr("Toggle sidebar") },
                    { keys: "Ctrl+F", action: qsTr("Search events") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24

                    Label {
                        Layout.preferredWidth: 108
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
