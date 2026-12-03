import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../singletons"

FloatingWindow {
    id: settingsWindow
    title: "Hyprland Settings"
    visible: Services.settingsOpen
    implicitWidth: 900
    implicitHeight: 640
    color: Theme.base

    onClosed: Services.settingsOpen = false
    onVisibleChanged: {
        if (visible) {
            Services.refreshInstalledFonts();
            refreshWallpapers();
        }
    }

    property int activeTab: 0
    property string newBindMod: "SUPER"
    property string newBindKey: ""
    property string newBindCmd: ""
    property var wallpaperList: []

    Process {
        id: wallpaperScanner
        command: ["sh", "-c", "mkdir -p \"$HOME/Pictures/Wallpapers\" && find \"$HOME/Pictures/Wallpapers\" \"$HOME/Pictures\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | sort -u | head -n 30"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").map((s) => s.trim()).filter((s) => s.length > 0);
                settingsWindow.wallpaperList = lines;
            }
        }
    }

    function refreshWallpapers() {
        if (!wallpaperScanner.running) wallpaperScanner.running = true;
    }

    readonly property var tabs: [
        { label: "Appearance", icon: "󰏘" },
        { label: "Theme",      icon: "󰔎" },
        { label: "Fonts",      icon: "" },
        { label: "Input",      icon: "󰌌" },
        { label: "Keybinds",   icon: "󰌏" },
        { label: "System",     icon: "" }
    ]

    // ---- Reusable UI Components ----
    component SectionCard: Rectangle {
        default property alias content: innerCol.data
        Layout.fillWidth: true
        implicitHeight: innerCol.implicitHeight + 28
        radius: Theme.radiusMedium
        color: Theme.surface0
        border.width: 1
        border.color: Theme.borderSubtle

        ColumnLayout {
            id: innerCol
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12
        }
    }

    component SectionHeader: Text {
        color: Theme.blue
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLarge
        font.bold: true
    }

    component SliderRow: ColumnLayout {
        id: sRow
        required property string label
        property string description: ""
        required property real value
        required property real minVal
        required property real maxVal
        property real step: 1
        property int decimals: 0
        property string suffix: ""
        signal valueEdited(real newValue)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: sRow.label
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeNormal
                    font.bold: true
                }
                Text {
                    visible: sRow.description !== ""
                    text: sRow.description
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            // Minus button
            Rectangle {
                implicitWidth: 24; implicitHeight: 24; radius: 6
                color: minusMouse.containsMouse ? Theme.surface2 : Theme.surface1
                Text { anchors.centerIn: parent; text: "−"; color: Theme.text; font.family: Theme.fontFamily }
                MouseArea {
                    id: minusMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const raw = Math.max(sRow.minVal, sRow.value - sRow.step);
                        sRow.valueEdited(Number(raw.toFixed(sRow.decimals)));
                    }
                }
            }

            Rectangle {
                implicitWidth: 64; implicitHeight: 24; radius: 6
                color: Theme.mantle
                Text {
                    anchors.centerIn: parent
                    text: sRow.value.toFixed(sRow.decimals) + sRow.suffix
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }

            // Plus button
            Rectangle {
                implicitWidth: 24; implicitHeight: 24; radius: 6
                color: plusMouse.containsMouse ? Theme.surface2 : Theme.surface1
                Text { anchors.centerIn: parent; text: "+"; color: Theme.text; font.family: Theme.fontFamily }
                MouseArea {
                    id: plusMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const raw = Math.min(sRow.maxVal, sRow.value + sRow.step);
                        sRow.valueEdited(Number(raw.toFixed(sRow.decimals)));
                    }
                }
            }
        }

        // Interactive Track
        Rectangle {
            id: track
            Layout.fillWidth: true
            implicitHeight: 10
            radius: 5
            color: Theme.surface1

            readonly property real ratio: Math.max(0, Math.min(1, (sRow.value - sRow.minVal) / (sRow.maxVal - sRow.minVal)))

            Rectangle {
                height: parent.height
                width: parent.width * track.ratio
                radius: 5
                color: Theme.blue
            }

            Rectangle {
                width: 16; height: 16; radius: 8
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * track.ratio - width / 2))
                color: Theme.text
                border.width: 2
                border.color: Theme.blue
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                function updateFromX(mx) {
                    const r = Math.max(0, Math.min(1, mx / track.width));
                    const raw = sRow.minVal + r * (sRow.maxVal - sRow.minVal);
                    const snapped = Math.round(raw / sRow.step) * sRow.step;
                    const clamped = Math.max(sRow.minVal, Math.min(sRow.maxVal, snapped));
                    sRow.valueEdited(Number(clamped.toFixed(sRow.decimals)));
                }
                onPressed: (mouse) => updateFromX(mouse.x)
                onPositionChanged: (mouse) => { if (pressed) updateFromX(mouse.x); }
            }
        }
    }

    component ToggleRow: RowLayout {
        id: tRow
        required property string label
        property string description: ""
        required property bool checked
        signal toggled(bool nextValue)

        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                text: tRow.label
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeNormal
                font.bold: true
            }
            Text {
                visible: tRow.description !== ""
                text: tRow.description
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        Rectangle {
            implicitWidth: 46; implicitHeight: 24; radius: 12
            color: tRow.checked ? Theme.blue : Theme.surface1

            Rectangle {
                width: 18; height: 18; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: tRow.checked ? (parent.width - width - 3) : 3
                color: tRow.checked ? Theme.base : Theme.text
                Behavior on x { NumberAnimation { duration: 120 } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tRow.toggled(!tRow.checked)
            }
        }
    }

    component ChoiceRow: RowLayout {
        id: cRow
        required property string label
        required property var options // [{ label, value }]
        required property var currentValue
        signal selected(var value)

        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: cRow.label
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeNormal
            font.bold: true
        }

        RowLayout {
            spacing: 6
            Repeater {
                model: cRow.options
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isActive: cRow.currentValue === modelData.value
                    implicitHeight: 28
                    implicitWidth: chTxt.implicitWidth + 18
                    radius: Theme.radiusSmall
                    color: isActive ? Theme.blue : Theme.surface1

                    Text {
                        id: chTxt
                        anchors.centerIn: parent
                        text: modelData.label
                        color: isActive ? Theme.base : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: isActive
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cRow.selected(modelData.value)
                    }
                }
            }
        }
    }

    component StyledInput: Rectangle {
        id: sInp
        property alias text: inp.text
        property string placeholder: ""
        signal edited(string newText)
        signal submitted()

        implicitHeight: 34
        radius: Theme.radiusSmall
        color: Theme.mantle
        border.width: 1
        border.color: inp.activeFocus ? Theme.blue : Theme.borderSubtle

        TextInput {
            id: inp
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            clip: true
            onTextEdited: sInp.edited(text)
            Keys.onReturnPressed: sInp.submitted()
            Keys.onEnterPressed: sInp.submitted()

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: sInp.placeholder
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                visible: !inp.text
            }
        }
    }

    component SearchableDropdown: ColumnLayout {
        id: dd
        required property string label
        required property string currentValue
        required property var items
        property bool searchable: true
        property bool expanded: false
        property string filterText: ""
        signal picked(string value)

        readonly property var filteredItems: {
            const list = Array.isArray(items) ? items : [];
            const q = filterText.trim().toLowerCase();
            if (!searchable || !q) return list;
            const out = [];
            for (let i = 0; i < list.length; i++) {
                if (String(list[i]).toLowerCase().indexOf(q) !== -1) {
                    out.push(list[i]);
                }
            }
            return out;
        }

        Layout.fillWidth: true
        spacing: 4

        Text {
            text: dd.label
            color: Theme.subtext
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        // Closed / Toggle Pill
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: Theme.radiusSmall
            color: Theme.mantle
            border.width: 1
            border.color: dd.expanded ? Theme.blue : Theme.borderSubtle

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: dd.currentValue || "Select..."
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Text {
                    text: dd.expanded ? "▴" : "▾"
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    dd.expanded = !dd.expanded;
                    if (dd.expanded) {
                        dd.filterText = "";
                        if (dd.searchable) {
                            Qt.callLater(() => ddSearchInput.forceActiveFocus());
                        }
                    }
                }
            }
        }

        // Expandable Dropdown List
        Rectangle {
            visible: dd.expanded
            Layout.fillWidth: true
            implicitHeight: ddCol.implicitHeight + 12
            radius: Theme.radiusSmall
            color: Theme.mantle
            border.width: 1
            border.color: Theme.blue

            ColumnLayout {
                id: ddCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 6

                Rectangle {
                    visible: dd.searchable
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 6
                    color: Theme.surface0
                    border.width: 1
                    border.color: ddSearchInput.activeFocus ? Theme.blue : Theme.borderSubtle

                    TextInput {
                        id: ddSearchInput
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        text: dd.filterText
                        onTextChanged: dd.filterText = text
                        Keys.onEscapePressed: dd.expanded = false

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Search installed fonts..."
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            visible: !ddSearchInput.text
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    implicitHeight: Math.min(180, Math.max(32, dd.filteredItems.length * 30))
                    clip: true
                    spacing: 2
                    model: dd.filteredItems

                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool isCur: modelData === dd.currentValue
                        width: ListView.view.width
                        implicitHeight: 28
                        radius: 6
                        color: isCur ? Theme.blue : (ddItemMouse.containsMouse ? Theme.surface0 : "transparent")

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: modelData
                            color: isCur ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: isCur
                        }

                        MouseArea {
                            id: ddItemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dd.expanded = false;
                                dd.picked(modelData);
                            }
                        }
                    }
                }

                Text {
                    visible: dd.filteredItems.length === 0
                    Layout.alignment: Qt.AlignHCenter
                    text: "No matching fonts found"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    // ---- Main Layout ----
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // LEFT SIDEBAR
        Rectangle {
            Layout.fillHeight: true
            implicitWidth: 210
            color: Theme.mantle

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                Text {
                    text: "Hyprland Studio"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTitle
                    font.bold: true
                }

                Text {
                    text: "Live Look & Feel"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.borderSubtle
                }

                Repeater {
                    model: settingsWindow.tabs
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool selected: settingsWindow.activeTab === index

                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: Theme.radiusSmall
                        color: selected ? Theme.blue : (tabM.containsMouse ? Theme.surface0 : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Text {
                                text: modelData.icon
                                color: selected ? Theme.base : Theme.blue
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.label
                                color: selected ? Theme.base : Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeNormal
                                font.bold: selected
                            }
                        }

                        MouseArea {
                            id: tabM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsWindow.activeTab = index
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Text {
                    Layout.fillWidth: true
                    visible: Services.settingsStatus !== ""
                    text: "● " + Services.settingsStatus
                    color: Theme.green
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }

                // Save & Reload Hyprland button
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: Theme.radiusSmall
                    color: saveMouse.containsMouse ? Theme.lavender : Theme.blue

                    Text {
                        anchors.centerIn: parent
                        text: "Save & Reload"
                        color: Theme.base
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeNormal
                        font.bold: true
                    }

                    MouseArea {
                        id: saveMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Services.persistSettings(true)
                    }
                }

                // Reset Defaults button
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Theme.radiusSmall
                    color: rstMouse.containsMouse ? Theme.surface1 : Theme.surface0
                    border.width: 1
                    border.color: Theme.borderSubtle

                    Text {
                        anchors.centerIn: parent
                        text: "Reset Defaults"
                        color: Theme.red
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    MouseArea {
                        id: rstMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Services.resetAllSettings()
                    }
                }
            }
        }

        // RIGHT CONTENT AREA
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: contentCol.implicitHeight + 36

            ColumnLayout {
                id: contentCol
                width: parent.width - 36
                x: 18
                y: 18
                spacing: 14

                // ---- TAB 0: APPEARANCE ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 0
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        SectionHeader { text: "Spacing & Borders" }

                        SliderRow {
                            label: "Gaps In"
                            description: "Space between tiled windows"
                            value: Services.settings.gapsIn
                            minVal: 0; maxVal: 24; step: 1; suffix: " px"
                            onValueEdited: (v) => Services.setSetting("gapsIn", v, false)
                        }
                        SliderRow {
                            label: "Gaps Out"
                            description: "Space between windows and screen edges"
                            value: Services.settings.gapsOut
                            minVal: 0; maxVal: 36; step: 1; suffix: " px"
                            onValueEdited: (v) => Services.setSetting("gapsOut", v, false)
                        }
                        SliderRow {
                            label: "Border Size"
                            description: "Window border thickness"
                            value: Services.settings.borderSize
                            minVal: 0; maxVal: 6; step: 1; suffix: " px"
                            onValueEdited: (v) => Services.setSetting("borderSize", v, false)
                        }
                        SliderRow {
                            label: "Corner Rounding"
                            description: "Window corner radius"
                            value: Services.settings.rounding
                            minVal: 0; maxVal: 24; step: 1; suffix: " px"
                            onValueEdited: (v) => Services.setSetting("rounding", v, false)
                        }
                        SliderRow {
                            label: "Rounding Power"
                            description: "Corner curve: 1.0 triangle, 2.0 circle, 4.0 squircle"
                            value: Services.settings.roundingPower ?? 2.0
                            minVal: 1.0; maxVal: 10.0; step: 0.2; decimals: 1
                            onValueEdited: (v) => Services.setSetting("roundingPower", v, false)
                        }
                    }

                    SectionCard {
                        SectionHeader { text: "Opacity, Blur & Layout" }

                        SliderRow {
                            label: "Active Opacity"
                            value: Services.settings.activeOpacity
                            minVal: 0.60; maxVal: 1.00; step: 0.02; decimals: 2
                            onValueEdited: (v) => Services.setSetting("activeOpacity", v, false)
                        }
                        SliderRow {
                            label: "Inactive Opacity"
                            value: Services.settings.inactiveOpacity
                            minVal: 0.50; maxVal: 1.00; step: 0.02; decimals: 2
                            onValueEdited: (v) => Services.setSetting("inactiveOpacity", v, false)
                        }
                        ToggleRow {
                            label: "Background Blur"
                            description: "Frosted glass effect behind transparent windows"
                            checked: Services.settings.blurEnabled
                            onToggled: (v) => Services.setSetting("blurEnabled", v, false)
                        }
                        SliderRow {
                            label: "Blur Size"
                            value: Services.settings.blurSize
                            minVal: 1; maxVal: 16; step: 1
                            onValueEdited: (v) => Services.setSetting("blurSize", v, false)
                        }
                        SliderRow {
                            label: "Blur Passes"
                            value: Services.settings.blurPasses
                            minVal: 1; maxVal: 4; step: 1
                            onValueEdited: (v) => Services.setSetting("blurPasses", v, false)
                        }
                        ToggleRow {
                            label: "Animations"
                            description: "Smooth workspace and window transitions"
                            checked: Services.settings.animationsEnabled
                            onToggled: (v) => Services.setSetting("animationsEnabled", v, false)
                        }
                        ChoiceRow {
                            label: "Tiling Layout"
                            currentValue: Services.settings.layout
                            options: [
                                { label: "Dwindle", value: "dwindle" },
                                { label: "Master",  value: "master" }
                            ]
                            onSelected: (v) => Services.setSetting("layout", v, false)
                        }
                    }
                }

                // ---- TAB 1: THEME & COLORS ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 1
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        SectionHeader { text: "Color Theme Preset" }
                        Text {
                            text: "Applies instantly to Quickshell (bar, launcher, OSD, notifications) and Hyprland borders."
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10

                            Repeater {
                                model: ["gruvbox-material", "tokyo-night", "catppuccin-mocha", "nord", "gruvbox-dark", "rose-pine"]

                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property var preset: Theme.presets[modelData]
                                    readonly property bool isActive: Services.settings.themePreset === modelData

                                    Layout.fillWidth: true
                                    implicitHeight: 62
                                    radius: Theme.radiusSmall
                                    color: preset.base
                                    border.width: isActive ? 2 : 1
                                    border.color: isActive ? Theme.blue : Theme.borderSubtle

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 12
                                        spacing: 10

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Text {
                                                text: preset.label
                                                color: preset.text
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeNormal
                                                font.bold: isActive
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                            Text {
                                                text: isActive ? "Active" : "Click to apply"
                                                color: preset.subtext
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeSmall
                                            }
                                        }

                                        Row {
                                            spacing: 4
                                            Repeater {
                                                model: [preset.blue, preset.mauve, preset.green, preset.peach]
                                                delegate: Rectangle {
                                                    required property color modelData
                                                    width: 14; height: 14; radius: 7
                                                    color: modelData
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.setSetting("themePreset", modelData, false)
                                    }
                                }
                            }
                        }
                    }

                    SectionCard {
                        SectionHeader { text: "Accent Color" }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Repeater {
                                model: ["blue", "mauve", "teal", "green", "peach", "red", "lavender"]
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool isActive: Services.settings.accentName === modelData
                                    readonly property color swatchColor: Theme.accentPalette[modelData]

                                    Layout.fillWidth: true
                                    implicitHeight: 42
                                    radius: Theme.radiusSmall
                                    color: Theme.surface1
                                    border.width: isActive ? 2 : 1
                                    border.color: isActive ? swatchColor : "transparent"

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 2
                                        Rectangle {
                                            Layout.alignment: Qt.AlignHCenter
                                            width: 14; height: 14; radius: 7
                                            color: swatchColor
                                        }
                                        Text {
                                            text: modelData
                                            color: Theme.text
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.setSetting("accentName", modelData, false)
                                    }
                                }
                            }
                        }
                    }

                    SectionCard {
                        RowLayout {
                            Layout.fillWidth: true
                            SectionHeader { text: "Wallpapers (~/Pictures/Wallpapers)"; Layout.fillWidth: true }
                            Rectangle {
                                implicitHeight: 28; implicitWidth: wpRefTxt.implicitWidth + 16
                                radius: Theme.radiusSmall
                                color: Theme.surface1
                                Text {
                                    id: wpRefTxt
                                    anchors.centerIn: parent
                                    text: "↻ Scan"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: settingsWindow.refreshWallpapers()
                                }
                            }
                            Rectangle {
                                implicitHeight: 28; implicitWidth: wpClrTxt.implicitWidth + 16
                                radius: Theme.radiusSmall
                                color: Theme.surface1
                                Text {
                                    id: wpClrTxt
                                    anchors.centerIn: parent
                                    text: "Solid Theme Color"
                                    color: Theme.subtext
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.setWallpaper("")
                                }
                            }
                        }

                        Text {
                            visible: settingsWindow.wallpaperList.length === 0
                            text: "Drop .png, .jpg, or .webp images into ~/Pictures/Wallpapers/ and click Scan."
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        GridLayout {
                            visible: settingsWindow.wallpaperList.length > 0
                            Layout.fillWidth: true
                            columns: 3
                            columnSpacing: 10
                            rowSpacing: 10

                            Repeater {
                                model: settingsWindow.wallpaperList
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool isCur: Services.settings.wallpaperPath === modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 96
                                    radius: Theme.radiusSmall
                                    clip: true
                                    color: Theme.mantle
                                    border.width: isCur ? 2 : 1
                                    border.color: isCur ? Theme.blue : Theme.borderSubtle

                                    Image {
                                        anchors.fill: parent
                                        fillMode: Image.PreserveAspectCrop
                                        source: "file://" + modelData
                                        asynchronous: true
                                    }

                                    Rectangle {
                                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                        implicitHeight: 22
                                        color: Qt.rgba(0, 0, 0, 0.65)
                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideMiddle
                                            text: modelData.split("/").pop()
                                            color: "#ffffff"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.setWallpaper(modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- TAB 2: FONTS ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 2
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                SectionHeader { text: "Typography & Icon Fallback" }
                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: "Select any installed system font family and its weight separately (" + Services.installedFontFamilies.length + " families detected). Click Apply Fonts to update Quickshell, GTK, Qt, Fontconfig, and Alacritty."
                                    color: Theme.subtext
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            Rectangle {
                                implicitHeight: 32; implicitWidth: refFontsTxt.implicitWidth + 16
                                radius: Theme.radiusSmall
                                color: refFontsM.containsMouse ? Theme.surface2 : Theme.surface1
                                Text {
                                    id: refFontsTxt
                                    anchors.centerIn: parent
                                    text: "↻ Refresh"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    id: refFontsM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.refreshInstalledFonts()
                                }
                            }

                            Rectangle {
                                implicitHeight: 32; implicitWidth: applyFontsTxt.implicitWidth + 20
                                radius: Theme.radiusSmall
                                color: applyFontsM.containsMouse ? Theme.lavender : Theme.blue
                                Text {
                                    id: applyFontsTxt
                                    anchors.centerIn: parent
                                    text: "Apply Fonts"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }
                                MouseArea {
                                    id: applyFontsM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.applyFontSettings()
                                }
                            }
                        }
                    }

                    Repeater {
                        model: [
                            {
                                title: "Interface Font",
                                desc: "Used for desktop shell, GTK/Qt UI, and menus (falls back to Nerd Font for icons only)",
                                fontKey: "interfaceFont",
                                weightKey: "interfaceFontWeight",
                                sizeKey: "interfaceFontSize",
                                minSz: 8, maxSz: 16
                            },
                            {
                                title: "Document Font",
                                desc: "Used for document viewers and serif/reading surfaces (falls back to Nerd Font for icons only)",
                                fontKey: "documentFont",
                                weightKey: "documentFontWeight",
                                sizeKey: "documentFontSize",
                                minSz: 8, maxSz: 16
                            },
                            {
                                title: "Monospace Font",
                                desc: "Used for code blocks, editors, and as base text font when Nerd Font is symbols-only",
                                fontKey: "monospaceFont",
                                weightKey: "monospaceFontWeight",
                                sizeKey: "monospaceFontSize",
                                minSz: 8, maxSz: 18
                            },
                            {
                                title: "Nerd Font (Terminal & Icon Fallback)",
                                desc: "Used directly by Alacritty terminal and as icon-only fallback for Interface/Document fonts",
                                fontKey: "nerdFont",
                                weightKey: "nerdFontWeight",
                                sizeKey: "",
                                minSz: 8, maxSz: 16
                            }
                        ]

                        delegate: SectionCard {
                            id: fontCard
                            required property var modelData
                            readonly property string curFont: String(Services.settings[modelData.fontKey] ?? "")
                            readonly property string curWeight: String(Services.settings[modelData.weightKey] ?? "Regular")
                            readonly property var availableWeights: Services.stylesForFamily(curFont)

                            SectionHeader { text: fontCard.modelData.title }
                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: fontCard.modelData.desc
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                SearchableDropdown {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 3
                                    Layout.alignment: Qt.AlignTop
                                    label: "Font Family"
                                    currentValue: fontCard.curFont
                                    items: Services.installedFontFamilies
                                    searchable: true
                                    onPicked: (fam) => {
                                        const styles = Services.stylesForFamily(fam);
                                        let nextWt = fontCard.curWeight;
                                        if (styles.indexOf(nextWt) === -1) {
                                            nextWt = styles.indexOf("Regular") !== -1 ? "Regular" : styles[0];
                                        }
                                        const copy = Object.assign({}, Services.settings);
                                        copy[fontCard.modelData.fontKey] = fam;
                                        copy[fontCard.modelData.weightKey] = nextWt;
                                        Services.settings = copy;
                                        Services.settingsStatus = "Click Apply Fonts";
                                    }
                                }

                                SearchableDropdown {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 2
                                    Layout.alignment: Qt.AlignTop
                                    label: "Weight / Style"
                                    currentValue: fontCard.curWeight
                                    items: fontCard.availableWeights
                                    searchable: false
                                    onPicked: (wt) => {
                                        const copy = Object.assign({}, Services.settings);
                                        copy[fontCard.modelData.weightKey] = wt;
                                        Services.settings = copy;
                                        Services.settingsStatus = "Click Apply Fonts";
                                    }
                                }
                            }

                            // Live Preview Strip
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 6
                                color: Theme.mantle
                                border.width: 1
                                border.color: Theme.borderSubtle

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    text: "AaBbCc 0123456789 — The quick brown fox  󰣇  "
                                    color: Theme.text
                                    font.family: fontCard.curFont
                                    font.weight: Theme.qtWeightFromStyle(fontCard.curWeight)
                                    font.italic: Theme.isItalicStyle(fontCard.curWeight)
                                    font.pixelSize: fontCard.modelData.sizeKey !== ""
                                        ? Number(Services.settings[fontCard.modelData.sizeKey] ?? 11) + 2
                                        : 13
                                }
                            }

                            SliderRow {
                                visible: fontCard.modelData.sizeKey !== ""
                                label: "Font Size"
                                value: fontCard.modelData.sizeKey !== "" ? Number(Services.settings[fontCard.modelData.sizeKey] ?? 10) : 10
                                minVal: fontCard.modelData.minSz
                                maxVal: fontCard.modelData.maxSz
                                step: 1
                                suffix: " pt"
                                onValueEdited: (v) => {
                                    const copy = Object.assign({}, Services.settings);
                                    copy[fontCard.modelData.sizeKey] = v;
                                    Services.settings = copy;
                                    Services.settingsStatus = "Click Apply Fonts";
                                }
                            }
                        }
                    }
                }

                // ---- TAB 3: INPUT & TOUCHPAD ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 3
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        SectionHeader { text: "Keyboard & Mouse" }

                        ChoiceRow {
                            label: "Keyboard Layout"
                            currentValue: Services.settings.kbLayout
                            options: [
                                { label: "US", value: "us" },
                                { label: "UK", value: "gb" },
                                { label: "DE", value: "de" },
                                { label: "FR", value: "fr" },
                                { label: "IN", value: "in" }
                            ]
                            onSelected: (v) => Services.setSetting("kbLayout", v, false)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Text {
                                text: "Custom XKB Layout"
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            StyledInput {
                                Layout.fillWidth: true
                                text: Services.settings.kbLayout
                                placeholder: "e.g. us, us,ru, es..."
                                onEdited: (t) => {
                                    if (t.trim().length > 0) {
                                        Services.setSetting("kbLayout", t.trim(), false);
                                    }
                                }
                            }
                        }

                        SliderRow {
                            label: "Pointer Sensitivity"
                            description: "Mouse & touchpad speed (-1.0 to 1.0)"
                            value: Services.settings.sensitivity
                            minVal: -1.0; maxVal: 1.0; step: 0.05; decimals: 2
                            onValueEdited: (v) => Services.setSetting("sensitivity", v, false)
                        }

                        ChoiceRow {
                            label: "Focus Follows Mouse"
                            currentValue: Services.settings.followMouse
                            options: [
                                { label: "Click",    value: 0 },
                                { label: "Hover",    value: 1 },
                                { label: "Strict",   value: 2 }
                            ]
                            onSelected: (v) => Services.setSetting("followMouse", v, false)
                        }
                    }

                    SectionCard {
                        SectionHeader { text: "Laptop Touchpad" }

                        ToggleRow {
                            label: "Natural Scrolling"
                            description: "Reverse vertical scroll direction"
                            checked: Services.settings.naturalScroll
                            onToggled: (v) => Services.setSetting("naturalScroll", v, false)
                        }
                        ToggleRow {
                            label: "Tap to Click"
                            description: "Single tap acts as left mouse click"
                            checked: Services.settings.tapToClick
                            onToggled: (v) => Services.setSetting("tapToClick", v, false)
                        }
                        ToggleRow {
                            label: "Disable While Typing"
                            description: "Prevent accidental palm touches when typing"
                            checked: Services.settings.disableWhileTyping
                            onToggled: (v) => Services.setSetting("disableWhileTyping", v, false)
                        }
                        ToggleRow {
                            label: "3-Finger Workspace Swipe"
                            description: "Horizontal 3-finger swipe switches workspaces (reloads Hyprland)"
                            checked: Services.settings.workspaceSwipe
                            onToggled: (v) => Services.setSetting("workspaceSwipe", v, true)
                        }
                    }
                }

                // ---- TAB 4: KEYBINDS ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 4
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        SectionHeader { text: "Global Modifier & Add Keybind" }

                        ChoiceRow {
                            label: "Primary Modifier (for arrows & workspaces)"
                            currentValue: Services.settings.mainMod
                            options: [
                                { label: "SUPER (Win)", value: "SUPER" },
                                { label: "ALT",         value: "ALT" }
                            ]
                            onSelected: (v) => Services.setSetting("mainMod", v, true)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            StyledInput {
                                implicitWidth: 120
                                text: settingsWindow.newBindMod
                                placeholder: "SUPER"
                                onEdited: (t) => settingsWindow.newBindMod = t.trim()
                            }
                            StyledInput {
                                implicitWidth: 100
                                text: settingsWindow.newBindKey
                                placeholder: "Key (e.g. W)"
                                onEdited: (t) => settingsWindow.newBindKey = t.trim()
                            }
                            StyledInput {
                                Layout.fillWidth: true
                                text: settingsWindow.newBindCmd
                                placeholder: "Command to execute (e.g. alacritty -e btop)"
                                onEdited: (t) => settingsWindow.newBindCmd = t
                            }
                            Rectangle {
                                implicitWidth: 76; implicitHeight: 34; radius: Theme.radiusSmall
                                color: Theme.green
                                Text {
                                    anchors.centerIn: parent
                                    text: "+ Add"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (settingsWindow.newBindKey && settingsWindow.newBindCmd.trim()) {
                                            const updated = Services.settings.keybinds.slice();
                                            updated.push({
                                                id: "custom-" + Date.now(),
                                                label: "Custom",
                                                mod: settingsWindow.newBindMod,
                                                key: settingsWindow.newBindKey,
                                                action: "exec",
                                                value: settingsWindow.newBindCmd.trim()
                                            });
                                            settingsWindow.newBindKey = "";
                                            settingsWindow.newBindCmd = "";
                                            Services.setKeybinds(updated);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SectionCard {
                        RowLayout {
                            Layout.fillWidth: true
                            SectionHeader { text: "Configured Shortcuts"; Layout.fillWidth: true }
                            Rectangle {
                                implicitHeight: 28; implicitWidth: applyBindsTxt.implicitWidth + 18
                                radius: Theme.radiusSmall
                                color: Theme.blue
                                Text {
                                    id: applyBindsTxt
                                    anchors.centerIn: parent
                                    text: "Apply Keybinds"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.persistSettings(true)
                                }
                            }
                        }

                        Repeater {
                            model: Services.settings.keybinds
                            delegate: RowLayout {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    Layout.preferredWidth: 140
                                    elide: Text.ElideRight
                                    text: modelData.label || modelData.action
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: true
                                }

                                StyledInput {
                                    implicitWidth: 115
                                    text: modelData.mod || ""
                                    placeholder: "Mod"
                                    onEdited: (t) => {
                                        Services.settings.keybinds[index].mod = t.trim();
                                        Services.settingsStatus = "Click Apply Keybinds";
                                    }
                                }

                                StyledInput {
                                    implicitWidth: 95
                                    text: modelData.key || ""
                                    placeholder: "Key"
                                    onEdited: (t) => {
                                        Services.settings.keybinds[index].key = t.trim();
                                        Services.settingsStatus = "Click Apply Keybinds";
                                    }
                                }

                                StyledInput {
                                    Layout.fillWidth: true
                                    text: modelData.action === "exec" ? (modelData.value || "") : ("[" + modelData.action + "]")
                                    placeholder: "Command"
                                    onEdited: (t) => {
                                        if (modelData.action === "exec") {
                                            Services.settings.keybinds[index].value = t;
                                            Services.settingsStatus = "Click Apply Keybinds";
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: 26; implicitHeight: 28; radius: 6
                                    color: rmBindM.containsMouse ? Theme.red : Theme.surface1
                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: rmBindM.containsMouse ? Theme.base : Theme.subtext
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                    MouseArea {
                                        id: rmBindM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const arr = Services.settings.keybinds.slice();
                                            arr.splice(index, 1);
                                            Services.setKeybinds(arr);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- TAB 5: DISPLAY & SYSTEM ----
                ColumnLayout {
                    visible: settingsWindow.activeTab === 5
                    Layout.fillWidth: true
                    spacing: 14

                    SectionCard {
                        SectionHeader { text: "Display, Power & Notifications" }

                        ChoiceRow {
                            label: "Display Scale"
                            currentValue: Services.settings.monitorScale
                            options: [
                                { label: "100%", value: "1" },
                                { label: "125%", value: "1.25" },
                                { label: "150%", value: "1.5" },
                                { label: "Auto", value: "auto" }
                            ]
                            onSelected: (v) => Services.setSetting("monitorScale", v, true)
                        }

                        ChoiceRow {
                            label: "Laptop Power Profile"
                            currentValue: PowerProfiles.profile
                            options: [
                                { label: "Power Saver", value: PowerProfile.PowerSaver },
                                { label: "Balanced",    value: PowerProfile.Balanced },
                                { label: "Performance", value: PowerProfile.Performance }
                            ]
                            onSelected: (v) => Services.setPowerProfile(v)
                        }

                        ToggleRow {
                            label: "Do Not Disturb"
                            description: "Silence floating notification popups"
                            checked: Services.doNotDisturb
                            onToggled: (v) => Services.doNotDisturb = v
                        }

                        ToggleRow {
                            label: "Night Light (hyprsunset)"
                            description: "Warm color filter to reduce blue light"
                            checked: !!Services.settings.nightLightEnabled
                            onToggled: (v) => Services.setSetting("nightLightEnabled", v, false)
                        }

                        SliderRow {
                            visible: !!Services.settings.nightLightEnabled
                            label: "Night Light Temperature"
                            value: Services.settings.nightLightTemp ?? 4500
                            minVal: 2500; maxVal: 6500; step: 100; suffix: " K"
                            onValueEdited: (v) => Services.setSetting("nightLightTemp", v, false)
                        }

                        ChoiceRow {
                            visible: Services.batteryThresholdPath !== ""
                            label: "Battery Charge Limit"
                            currentValue: Services.batteryThresholdValue <= 85 ? 80 : 100
                            options: [
                                { label: "80% Conservation", value: 80 },
                                { label: "100% Full",        value: 100 }
                            ]
                            onSelected: (v) => Services.setBatteryThreshold(v)
                        }
                    }

                    SectionCard {
                        SectionHeader { text: "System Utilities" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: [
                                    { label: "Audio Mixer",   cmd: ["pavucontrol"] },
                                    { label: "Bluetooth",     cmd: ["blueman-manager"] },
                                    { label: "Network",       cmd: ["nm-connection-editor"] },
                                    { label: "Qt6 Theme",     cmd: ["qt6ct"] },
                                    { label: "Shortcuts",     cmd: ["qs", "ipc", "call", "shell", "toggleCheatsheet"] }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: Theme.radiusSmall
                                    color: utilM.containsMouse ? Theme.blue : Theme.surface1
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        color: utilM.containsMouse ? Theme.base : Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: utilM.containsMouse
                                    }
                                    MouseArea {
                                        id: utilM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Services.runDetached(modelData.cmd)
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
