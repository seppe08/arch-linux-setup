import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "../singletons"

PanelWindow {
    id: ccWindow
    visible: Services.controlCenterOpen
    color: "transparent"

    anchors {
        top: true
        right: true
    }
    margins {
        top: 56
        right: 12
    }
    implicitWidth: 400
    implicitHeight: Math.min(680, ccCol.implicitHeight + 28)

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-controlcenter"
    WlrLayershell.keyboardFocus: Services.controlCenterOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    property bool wifiEnabled: true
    property string activeWifiSsid: ""
    property var wifiNetworks: []
    property bool wifiListExpanded: false
    property bool btPowered: false

    onVisibleChanged: {
        if (visible) {
            refreshNetworkAndBt();
            Qt.callLater(() => ccRect.forceActiveFocus());
        }
    }

    function refreshNetworkAndBt() {
        if (!wifiRadioProc.running) wifiRadioProc.running = true;
        if (!wifiScanProc.running) wifiScanProc.running = true;
        if (!btStatusProc.running) btStatusProc.running = true;
    }

    Process {
        id: wifiRadioProc
        command: ["nmcli", "radio", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: ccWindow.wifiEnabled = this.text.trim() === "enabled"
        }
    }

    Process {
        id: wifiScanProc
        command: ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "dev", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {};
                const list = [];
                let activeSsid = "";
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const parts = line.split(":");
                    if (parts.length < 4) continue;
                    const inUse = parts[0] === "*";
                    const sec = parts[parts.length - 1] || "";
                    const sig = parseInt(parts[parts.length - 2] || "0", 10);
                    const ssid = parts.slice(1, parts.length - 2).join(":");
                    if (!ssid || seen[ssid]) continue;
                    seen[ssid] = true;
                    if (inUse) activeSsid = ssid;
                    list.push({ ssid: ssid, signal: isNaN(sig) ? 0 : sig, security: sec, active: inUse });
                }
                list.sort((a, b) => (b.active ? 1 : 0) - (a.active ? 1 : 0) || b.signal - a.signal);
                ccWindow.activeWifiSsid = activeSsid;
                ccWindow.wifiNetworks = list.slice(0, 12);
            }
        }
    }

    Process {
        id: btStatusProc
        command: ["sh", "-c", "bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: ccWindow.btPowered = this.text.trim() === "yes"
        }
    }

    Process {
        id: toggleActionProc
        onExited: ccWindow.refreshNetworkAndBt()
    }

    component QuickTile: Rectangle {
        id: qtTile
        required property string icon
        required property string title
        property string subtitle: ""
        required property bool active
        property color activeColor: Theme.blue
        signal clicked()
        signal secondaryClicked()

        Layout.fillWidth: true
        implicitHeight: 54
        radius: Theme.radiusMedium
        color: active ? activeColor : (qtM.containsMouse ? Theme.surface1 : Theme.surface0)
        border.width: 1
        border.color: active ? activeColor : Theme.borderSubtle

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 10

            Text {
                text: qtTile.icon
                color: qtTile.active ? Theme.base : qtTile.activeColor
                font.family: Theme.fontFamily
                font.pixelSize: 17
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: qtTile.title
                    color: qtTile.active ? Theme.base : Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    visible: qtTile.subtitle !== ""
                    text: qtTile.subtitle
                    color: qtTile.active ? Theme.mantle : Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }
        }

        MouseArea {
            id: qtM
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: (m) => {
                if (m.button === Qt.RightButton) qtTile.secondaryClicked();
                else qtTile.clicked();
            }
        }
    }

    component CompactSlider: RowLayout {
        id: cs
        required property string icon
        required property real value
        required property real minVal
        required property real maxVal
        property color fillColor: Theme.blue
        signal iconClicked()
        signal moved(real val)

        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.preferredWidth: 22
            horizontalAlignment: Text.AlignHCenter
            text: cs.icon
            color: cs.fillColor
            font.family: Theme.fontFamily
            font.pixelSize: 15
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: cs.iconClicked()
            }
        }

        Rectangle {
            id: csTrack
            Layout.fillWidth: true
            implicitHeight: 10
            radius: 5
            color: Theme.surface1
            readonly property real ratio: Math.max(0, Math.min(1, (cs.value - cs.minVal) / (cs.maxVal - cs.minVal)))

            Rectangle {
                height: parent.height
                width: parent.width * csTrack.ratio
                radius: 5
                color: cs.fillColor
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                function applyX(mx) {
                    const r = Math.max(0, Math.min(1, mx / csTrack.width));
                    cs.moved(cs.minVal + r * (cs.maxVal - cs.minVal));
                }
                onPressed: (m) => applyX(m.x)
                onPositionChanged: (m) => { if (pressed) applyX(m.x); }
            }
        }

        Text {
            Layout.preferredWidth: 40
            horizontalAlignment: Text.AlignRight
            text: Math.round(cs.value) + "%"
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    Rectangle {
        id: ccRect
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.overlayBg
        border.width: 2
        border.color: Theme.blue

        Keys.onEscapePressed: Services.controlCenterOpen = false

        ColumnLayout {
            id: ccCol
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // Header
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "Control Center"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeLarge
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: Services.batteryAvailable
                    text: Services.batteryIcon() + " " + Services.batteryPercent + "%"
                    color: Theme.green
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }
            }

            // 2x3 Quick Toggles Grid
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                QuickTile {
                    icon: ccWindow.wifiEnabled ? "" : "󰖪"
                    title: "Wi-Fi"
                    subtitle: ccWindow.wifiEnabled ? (ccWindow.activeWifiSsid || "On (tap to list)") : "Disabled"
                    active: ccWindow.wifiEnabled
                    onClicked: ccWindow.wifiListExpanded = !ccWindow.wifiListExpanded
                    onSecondaryClicked: {
                        toggleActionProc.command = ["nmcli", "radio", "wifi", ccWindow.wifiEnabled ? "off" : "on"];
                        toggleActionProc.running = true;
                    }
                }

                QuickTile {
                    icon: ""
                    title: "Bluetooth"
                    subtitle: ccWindow.btPowered ? "On (right-click mgr)" : "Off"
                    active: ccWindow.btPowered
                    activeColor: Theme.lavender
                    onClicked: {
                        toggleActionProc.command = ["bluetoothctl", "power", ccWindow.btPowered ? "off" : "on"];
                        toggleActionProc.running = true;
                    }
                    onSecondaryClicked: Services.runDetached(["blueman-manager"])
                }

                QuickTile {
                    icon: Services.powerProfileIcon()
                    title: "Power"
                    subtitle: Services.powerProfileLabel()
                    active: true
                    activeColor: Theme.teal
                    onClicked: Services.cyclePowerProfile()
                }

                QuickTile {
                    icon: "󰖔"
                    title: "Night Light"
                    subtitle: Services.settings.nightLightEnabled ? ((Services.settings.nightLightTemp || 4500) + "K") : "Off"
                    active: !!Services.settings.nightLightEnabled
                    activeColor: Theme.peach
                    onClicked: Services.toggleNightLight()
                }

                QuickTile {
                    icon: Services.doNotDisturb ? "" : ""
                    title: "Do Not Disturb"
                    subtitle: Services.doNotDisturb ? "Silenced" : "Active"
                    active: Services.doNotDisturb
                    activeColor: Theme.mauve
                    onClicked: Services.doNotDisturb = !Services.doNotDisturb
                }

                QuickTile {
                    icon: ""
                    title: Services.recordingActive ? "Stop Rec" : "Record"
                    subtitle: Services.recordingActive ? "Recording screen" : "wf-recorder"
                    active: Services.recordingActive
                    activeColor: Theme.red
                    onClicked: Services.toggleRecording()
                }
            }

            // Expandable Wi-Fi Network Picker
            Rectangle {
                visible: ccWindow.wifiListExpanded
                Layout.fillWidth: true
                implicitHeight: wifiListCol.implicitHeight + 16
                radius: Theme.radiusMedium
                color: Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                ColumnLayout {
                    id: wifiListCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Wi-Fi Networks"
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Theme.fontSizeSmall
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: ccWindow.wifiEnabled ? "Disable" : "Enable"
                            color: Theme.yellow
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    toggleActionProc.command = ["nmcli", "radio", "wifi", ccWindow.wifiEnabled ? "off" : "on"];
                                    toggleActionProc.running = true;
                                }
                            }
                        }
                        Text {
                            text: "Settings"
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Services.runDetached(["nm-connection-editor"])
                            }
                        }
                    }

                    Repeater {
                        model: ccWindow.wifiNetworks
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 30
                            radius: 6
                            color: modelData.active ? Theme.blue : (wNetM.containsMouse ? Theme.surface1 : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: (modelData.active ? "✓ " : "") + modelData.ssid
                                    color: modelData.active ? Theme.base : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.bold: modelData.active
                                }
                                Text {
                                    text: modelData.signal + "%"
                                    color: modelData.active ? Theme.base : Theme.subtext
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }

                            MouseArea {
                                id: wNetM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Services.runDetached([
                                        "sh", "-c",
                                        "nmcli dev wifi connect \"$1\" >/dev/null 2>&1 || nm-connection-editor",
                                        "_", modelData.ssid
                                    ]);
                                }
                            }
                        }
                    }
                }
            }

            // Audio & Brightness Sliders
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: slidersCol.implicitHeight + 20
                radius: Theme.radiusMedium
                color: Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                ColumnLayout {
                    id: slidersCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 10

                    CompactSlider {
                        icon: Services.audioMuted ? "" : ""
                        value: Services.audioMuted ? 0 : Math.min(100, Services.volumePercent)
                        minVal: 0; maxVal: 100
                        fillColor: Services.audioMuted ? Theme.subtext : Theme.blue
                        onIconClicked: Services.toggleMute()
                        onMoved: (v) => {
                            if (Services.audioSink?.audio) {
                                Services.audioSink.audio.muted = false;
                                Services.audioSink.audio.volume = v / 100.0;
                            }
                        }
                    }

                    CompactSlider {
                        icon: ""
                        value: Services.brightnessPercent
                        minVal: 5; maxVal: 100
                        fillColor: Theme.yellow
                        onMoved: (v) => {
                            Services.brightnessPercent = Math.round(v);
                            Services.runDetached(["brightnessctl", "set", Math.round(v) + "%"]);
                        }
                    }
                }
            }

            // MPRIS Media Player Card (shown when a player is active)
            Repeater {
                model: Mpris.players.values.length > 0 ? [Mpris.players.values[0]] : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 68
                    radius: Theme.radiusMedium
                    color: Theme.surface0
                    border.width: 1
                    border.color: Theme.borderSubtle

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10

                        Image {
                            visible: (modelData.trackArtUrl || "") !== ""
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            fillMode: Image.PreserveAspectCrop
                            source: modelData.trackArtUrl || ""
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.trackTitle || "Playing Media"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.trackArtist || modelData.identity || ""
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }
                        }

                        RowLayout {
                            spacing: 6
                            Text {
                                text: "󰒮"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.previous()
                                }
                            }
                            Rectangle {
                                implicitWidth: 30; implicitHeight: 30; radius: 15
                                color: Theme.blue
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.isPlaying ? "" : ""
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.togglePlaying()
                                }
                            }
                            Text {
                                text: "󰒭"
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.next()
                                }
                            }
                        }
                    }
                }
            }

            // Footer Actions
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { label: "󰚩 Agent",      fn: "agent" },
                        { label: "󰌏 Keys",       fn: "cheatsheet" },
                        { label: "󰏖 Software",   fn: "software" },
                        { label: " Settings",   fn: "settings" },
                        { label: "⏻ Power",      fn: "power" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Theme.radiusSmall
                        color: fBtnM.containsMouse ? Theme.surface1 : Theme.surface0
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }
                        MouseArea {
                            id: fBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.fn === "agent") Services.toggleAgent();
                                else if (modelData.fn === "cheatsheet") Services.toggleCheatsheet();
                                else if (modelData.fn === "software") Services.toggleSoftware();
                                else if (modelData.fn === "settings") Services.toggleSettings();
                                else Services.togglePowerMenu();
                            }
                        }
                    }
                }
            }
        }
    }
}
