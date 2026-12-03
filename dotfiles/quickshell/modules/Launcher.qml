import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "../singletons"

PanelWindow {
    id: launcherWindow
    visible: Services.launcherOpen
    color: "transparent"

    implicitWidth: 560
    implicitHeight: 460

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: Services.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    property string searchQuery: ""
    property int selectedIndex: 0
    property var clipboardEntries: []

    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").filter((l) => l.trim().length > 0);
                launcherWindow.clipboardEntries = lines.slice(0, 120);
            }
        }
    }

    Process {
        id: clipMutateProc
        onExited: clipListProc.running = true
    }

    function refreshClipboard() {
        if (!clipListProc.running) {
            clipListProc.running = true;
        }
    }

    function deleteClipboardEntry(entry) {
        clipMutateProc.command = ["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "sh", entry];
        clipMutateProc.running = true;
    }

    function wipeClipboardHistory() {
        clipMutateProc.command = ["cliphist", "wipe"];
        clipMutateProc.running = true;
    }

    onVisibleChanged: {
        if (visible) {
            searchQuery = "";
            selectedIndex = 0;
            searchInput.text = "";
            Qt.callLater(() => searchInput.forceActiveFocus());
            if (Services.launcherMode === "clipboard") {
                refreshClipboard();
            }
        }
    }

    Connections {
        target: Services
        function onLauncherModeChanged() {
            launcherWindow.selectedIndex = 0;
            if (Services.launcherOpen && Services.launcherMode === "clipboard") {
                launcherWindow.refreshClipboard();
            }
        }
    }

    readonly property var filteredApps: {
        const q = searchQuery.trim().toLowerCase();
        const list = DesktopEntries.applications.values;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const app = list[i];
            if (!q || app.name.toLowerCase().includes(q) || (app.comment && app.comment.toLowerCase().includes(q))) {
                out.push(app);
            }
        }
        out.sort((a, b) => a.name.localeCompare(b.name));
        return out;
    }

    readonly property var filteredClipboard: {
        const q = searchQuery.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < clipboardEntries.length; i++) {
            const line = clipboardEntries[i];
            if (!q || line.toLowerCase().includes(q)) {
                out.push(line);
            }
        }
        return out;
    }

    readonly property var activeItems: Services.launcherMode === "clipboard" ? filteredClipboard : filteredApps

    function activateSelected() {
        if (activeItems.length === 0) return;
        const idx = Math.max(0, Math.min(selectedIndex, activeItems.length - 1));
        if (Services.launcherMode === "clipboard") {
            const entry = activeItems[idx];
            Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "sh", entry]);
        } else {
            activeItems[idx].execute();
        }
        Services.launcherOpen = false;
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.overlayBg
        border.width: 2
        border.color: Theme.blue

        Keys.onEscapePressed: Services.launcherOpen = false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Mode Tabs + Clipboard Wipe / Hint
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { id: "apps", label: "󰀻 Apps" },
                        { id: "clipboard", label: "󰅌 Clipboard" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: Services.launcherMode === modelData.id
                        implicitHeight: 30
                        implicitWidth: tabTxt.implicitWidth + 24
                        radius: Theme.radiusSmall
                        color: active ? Theme.blue : Theme.surface0

                        Text {
                            id: tabTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: active ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: active
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Services.launcherMode = modelData.id;
                                searchInput.forceActiveFocus();
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: Services.launcherMode === "clipboard" && launcherWindow.clipboardEntries.length > 0
                    implicitHeight: 28
                    implicitWidth: wipeTxt.implicitWidth + 16
                    radius: Theme.radiusSmall
                    color: wipeMouse.containsMouse ? Theme.surface1 : Theme.surface0

                    Text {
                        id: wipeTxt
                        anchors.centerIn: parent
                        text: "Wipe History"
                        color: Theme.red
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    MouseArea {
                        id: wipeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: launcherWindow.wipeClipboardHistory()
                    }
                }

                Text {
                    text: "Esc to close"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            // Search Input Box
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 42
                radius: Theme.radiusMedium
                color: Theme.surface0
                border.width: 1
                border.color: Theme.borderStrong

                TextInput {
                    id: searchInput
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeLarge
                    selectionColor: Theme.blue
                    selectedTextColor: Theme.base

                    onTextChanged: {
                        launcherWindow.searchQuery = text;
                        launcherWindow.selectedIndex = 0;
                    }

                    Keys.onUpPressed: {
                        if (launcherWindow.selectedIndex > 0) {
                            launcherWindow.selectedIndex--;
                            resultsList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onDownPressed: {
                        if (launcherWindow.selectedIndex < launcherWindow.activeItems.length - 1) {
                            launcherWindow.selectedIndex++;
                            resultsList.positionViewAtIndex(launcherWindow.selectedIndex, ListView.Contain);
                        }
                    }
                    Keys.onReturnPressed: launcherWindow.activateSelected()
                    Keys.onEnterPressed: launcherWindow.activateSelected()
                    Keys.onEscapePressed: Services.launcherOpen = false

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: Services.launcherMode === "clipboard" ? "Search clipboard history..." : "Search applications..."
                        color: Theme.subtext
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge
                        visible: !searchInput.text
                    }
                }
            }

            // Results List
            ListView {
                id: resultsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: launcherWindow.activeItems

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: index === launcherWindow.selectedIndex

                    width: resultsList.width
                    implicitHeight: 46
                    radius: Theme.radiusSmall
                    color: isSelected ? Theme.blue : (itemMouse.containsMouse ? Theme.surface0 : "transparent")

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: launcherWindow.selectedIndex = index
                        onClicked: {
                            launcherWindow.selectedIndex = index;
                            launcherWindow.activateSelected();
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        IconImage {
                            id: appIcon
                            readonly property string resolvedIcon: Services.launcherMode === "apps"
                                ? Quickshell.iconPath(modelData?.icon ?? "", true)
                                : ""
                            visible: resolvedIcon !== ""
                            implicitSize: 24
                            source: resolvedIcon
                            mipmap: true
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: Services.launcherMode === "clipboard"
                                    ? String(modelData).replace(/^[0-9]+\s+/, "")
                                    : (modelData?.name ?? "")
                                color: isSelected ? Theme.base : Theme.text
                                font.family: Theme.fontFamily
                                font.weight: isSelected ? Font.Bold : Theme.fontWeight
                                font.pixelSize: Theme.fontSizeNormal
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                visible: Services.launcherMode === "apps" && (modelData?.comment ?? "") !== ""
                                text: Services.launcherMode === "apps" ? (modelData?.comment ?? "") : ""
                                color: isSelected ? Theme.surface0 : Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        // Single-entry delete button in Clipboard mode
                        Rectangle {
                            visible: Services.launcherMode === "clipboard"
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: Theme.radiusSmall
                            color: delMouse.containsMouse ? Theme.red : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: delMouse.containsMouse ? Theme.base : (isSelected ? Theme.base : Theme.subtext)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: launcherWindow.deleteClipboardEntry(String(modelData))
                            }
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                visible: launcherWindow.activeItems.length === 0
                text: Services.launcherMode === "clipboard" ? "Clipboard history is empty" : "No matching applications"
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeNormal
            }
        }
    }
}
