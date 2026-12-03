import QtQuick
import QtQuick.Layouts
import Quickshell
import "../singletons"

FloatingWindow {
    id: agentWindow
    title: "Agent Diagnostics"
    visible: Services.agentOpen
    implicitWidth: 900
    implicitHeight: 640
    color: Theme.base

    property string activeTab: "agy" // "agy" | "health"
    property bool activeOnlyFilter: false

    onClosed: Services.agentOpen = false
    onVisibleChanged: {
        if (visible) {
            Services.runAgentScan();
            Services.refreshAgyStatus();
        }
    }

    readonly property var filteredSessions: {
        const list = Services.agySessions || [];
        if (!activeOnlyFilter) return list;
        return list.filter((s) => String(s.status || "").toLowerCase() === "active");
    }

    function severityColor(sev) {
        if (sev === "critical") return Theme.red;
        if (sev === "warning") return Theme.yellow;
        return Theme.blue;
    }

    function quotaColor(pct) {
        if (pct <= 15) return Theme.red;
        if (pct <= 40) return Theme.yellow;
        return Theme.green;
    }

    function runFixInTerminal(fixCmd) {
        if (!fixCmd) return;
        const script = [
            "echo '==> Suggested diagnostic/fix command:'",
            "printf '    %s\\n\\n' \"$1\"",
            "read -rp 'Run this command now? [y/N]: ' ans",
            "if [[ \"$ans\" =~ ^[Yy]$ ]]; then eval \"$1\"; fi",
            "echo",
            "read -rp 'Done. Press Enter to close...'"
        ].join("; ");
        Services.runDetached([
            "alacritty", "--title", "Software Task",
            "-e", "bash", "-c", script, "_", fixCmd
        ]);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // Header + Tab Switcher
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: "Agent & System Panel"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeTitle
                }
                Text {
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    text: agentWindow.activeTab === "agy"
                        ? (Services.agyAvailable
                            ? (Services.agySummary + "  •  " + Services.agyActiveCount + " active")
                            : "Antigravity CLI (agy) status")
                        : ("Last scan: " + Services.agentLastScan + "  •  Backend: " + Services.agentBackend)
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            // Segmented Tabs ('Antigravity CLI' | 'System Health')
            Rectangle {
                implicitHeight: 36
                implicitWidth: agTabRow.implicitWidth + 8
                radius: Theme.radiusMedium
                color: Theme.mantle
                border.width: 1
                border.color: Theme.borderSubtle

                RowLayout {
                    id: agTabRow
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: [
                            {
                                id: "agy",
                                label: Services.agyActiveCount > 0
                                    ? ("󰚩 Antigravity (" + Services.agyActiveCount + ")")
                                    : "󰚩 Antigravity"
                            },
                            {
                                id: "health",
                                label: Services.agentAlerts.length > 0
                                    ? ("󰒃 Health (" + Services.agentAlerts.length + ")")
                                    : "󰒃 Health"
                            }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isCur: agentWindow.activeTab === modelData.id
                            implicitHeight: 28
                            implicitWidth: agTLbl.implicitWidth + 20
                            radius: Theme.radiusSmall
                            color: isCur ? Theme.blue : (agTM.containsMouse ? Theme.surface0 : "transparent")

                            Text {
                                id: agTLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                color: isCur ? Theme.base : Theme.text
                                font.family: Theme.fontFamily
                                font.weight: isCur ? Font.Bold : Theme.fontWeight
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            MouseArea {
                                id: agTM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: agentWindow.activeTab = modelData.id
                            }
                        }
                    }
                }
            }

            // Contextual Action Button
            Rectangle {
                implicitHeight: 34
                implicitWidth: actHdrTxt.implicitWidth + 18
                radius: Theme.radiusSmall
                color: actHdrM.containsMouse ? Theme.surface1 : Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle
                Text {
                    id: actHdrTxt
                    anchors.centerIn: parent
                    text: agentWindow.activeTab === "agy" ? "+ New Session" : "⚙ Config"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                    id: actHdrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (agentWindow.activeTab === "agy") {
                            Services.runDetached([Services.settings.terminal || "alacritty", "-e", "agy"]);
                        } else {
                            Services.runDetached([
                                Services.settings.terminal || "alacritty",
                                "-e", "nvim", Services.homeDir + "/.config/arch-agent/config.env"
                            ]);
                        }
                    }
                }
            }

            Rectangle {
                implicitHeight: 34; implicitWidth: refHdrTxt.implicitWidth + 20
                radius: Theme.radiusSmall
                readonly property bool busy: agentWindow.activeTab === "agy" ? Services.agyBusy : Services.agentBusy
                enabled: !busy
                opacity: enabled ? 1.0 : 0.5
                color: refHdrM.containsMouse ? Theme.lavender : Theme.blue
                Text {
                    id: refHdrTxt
                    anchors.centerIn: parent
                    text: parent.busy ? "Refreshing..." : "↻ Refresh"
                    color: Theme.base
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                    id: refHdrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (agentWindow.activeTab === "agy") Services.refreshAgyStatus();
                        else Services.runAgentScan();
                    }
                }
            }
        }

        // ============================================================
        // TAB 1: ANTIGRAVITY CLI USAGE & ACTIVE SESSIONS
        // ============================================================
        ColumnLayout {
            visible: agentWindow.activeTab === "agy"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Missing agy state
            Rectangle {
                visible: !Services.agyAvailable && !Services.agyBusy
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radiusLarge
                color: Theme.surface0
                border.width: 1
                border.color: Theme.yellow

                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(520, parent.width - 48)
                    spacing: 8
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Antigravity CLI (agy) not detected in PATH"
                        color: Theme.yellow
                        font.family: Theme.fontFamily
                        font.weight: Font.Bold
                        font.pixelSize: Theme.fontSizeLarge
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: "Install Antigravity CLI and ensure 'agy' is in PATH to view live quota limits and active/idle agent sessions."
                        color: Theme.subtext
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }

            // Quota Usage Section
            Repeater {
                model: Services.agyAvailable ? Services.agyGroups : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: grpCol.implicitHeight + 24
                    radius: Theme.radiusMedium
                    color: Theme.surface0
                    border.width: 1
                    border.color: Theme.borderSubtle

                    ColumnLayout {
                        id: grpCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: modelData.name || "Quota Usage"
                                color: Theme.blue
                                font.family: Theme.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: Theme.fontSizeNormal
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: modelData.description || ""
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Repeater {
                                model: modelData.buckets || []
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property int pct: Number(modelData.percent ?? 0)
                                    readonly property color qCol: agentWindow.quotaColor(pct)
                                    Layout.fillWidth: true
                                    implicitHeight: bCol.implicitHeight + 18
                                    radius: Theme.radiusSmall
                                    color: Theme.mantle
                                    border.width: 1
                                    border.color: Theme.borderSubtle

                                    ColumnLayout {
                                        id: bCol
                                        anchors.fill: parent
                                        anchors.margins: 9
                                        spacing: 6

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: modelData.name || ""
                                                color: Theme.text
                                                font.family: Theme.fontFamily
                                                font.weight: Font.Bold
                                                font.pixelSize: Theme.fontSizeSmall
                                            }
                                            Text {
                                                text: pct + "%"
                                                color: qCol
                                                font.family: Theme.fontFamily
                                                font.weight: Font.Bold
                                                font.pixelSize: Theme.fontSizeNormal
                                            }
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: 8
                                            radius: 4
                                            color: Theme.surface1
                                            Rectangle {
                                                height: parent.height
                                                width: parent.width * Math.max(0, Math.min(1, pct / 100.0))
                                                radius: 4
                                                color: qCol
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Resets: " + (modelData.resetLocal || "")
                                            color: Theme.subtext
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Sessions Header + Active-Only Filter
            RowLayout {
                visible: Services.agyAvailable
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Agent Sessions"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeNormal
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [
                        { label: "All (" + Services.agySessions.length + ")", onlyActive: false },
                        { label: "Active Only (" + Services.agyActiveCount + ")", onlyActive: true }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSel: agentWindow.activeOnlyFilter === modelData.onlyActive
                        implicitHeight: 26
                        implicitWidth: fLbl.implicitWidth + 16
                        radius: Theme.radiusSmall
                        color: isSel ? Theme.blue : Theme.surface0
                        Text {
                            id: fLbl
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isSel ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.weight: isSel ? Font.Bold : Theme.fontWeight
                            font.pixelSize: Theme.fontSizeSmall
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: agentWindow.activeOnlyFilter = modelData.onlyActive
                        }
                    }
                }
            }

            // Sessions List
            ListView {
                visible: Services.agyAvailable
                id: sessionsListView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                model: agentWindow.filteredSessions

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isActive: String(modelData.status || "").toLowerCase() === "active"
                    width: sessionsListView.width
                    implicitHeight: sCol.implicitHeight + 20
                    radius: Theme.radiusMedium
                    color: Theme.surface0
                    border.width: 1
                    border.color: isActive ? Theme.green : Theme.borderSubtle

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12

                        ColumnLayout {
                            id: sCol
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    implicitHeight: 20
                                    implicitWidth: stLbl.implicitWidth + 12
                                    radius: 6
                                    color: isActive ? Theme.green : Theme.surface1
                                    Text {
                                        id: stLbl
                                        anchors.centerIn: parent
                                        text: isActive ? "ACTIVE" : (modelData.status || "idle")
                                        color: isActive ? Theme.base : Theme.subtext
                                        font.family: Theme.fontFamily
                                        font.weight: Font.Bold
                                        font.pixelSize: 10
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: modelData.title || "(untitled)"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: Theme.fontSizeNormal
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: "Modified: " + modelData.modified + "  •  Size: " + modelData.size + "  •  ID: " + modelData.id
                                color: Theme.subtext
                                font.family: Theme.monospaceFont
                                font.pixelSize: 10
                            }
                        }

                        Rectangle {
                            implicitWidth: 88
                            implicitHeight: 32
                            radius: Theme.radiusSmall
                            color: resM.containsMouse ? Theme.lavender : Theme.blue
                            Text {
                                anchors.centerIn: parent
                                text: "▶ Resume"
                                color: Theme.base
                                font.family: Theme.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: Theme.fontSizeSmall
                            }
                            MouseArea {
                                id: resM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Services.runDetached([
                                    Services.settings.terminal || "alacritty",
                                    "-e", "agy", "--resume", modelData.id
                                ])
                            }
                        }
                    }
                }
            }
        }

        // ============================================================
        // TAB 2: SYSTEM HEALTH & EARLY FAILURE DIAGNOSTICS
        // ============================================================
        ColumnLayout {
            visible: agentWindow.activeTab === "health"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            Rectangle {
                visible: Services.agentAlerts.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.radiusLarge
                color: Theme.surface0
                border.width: 1
                border.color: Theme.green

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    width: Math.min(540, parent.width - 48)

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "󰄬"
                        color: Theme.green
                        font.family: Theme.fontFamily
                        font.pixelSize: 44
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "All Systems Healthy"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.weight: Font.Bold
                        font.pixelSize: Theme.fontSizeTitle
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: "The background watcher checks failed systemd units, journalctl errors, Btrfs/disk capacity, and pacman health every 3 minutes and notifies you early if anything breaks."
                        color: Theme.subtext
                        font.family: Theme.fontFamily
                        font.weight: Theme.fontWeight
                        font.pixelSize: Theme.fontSizeNormal
                    }
                }
            }

            ListView {
                visible: Services.agentAlerts.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 10
                model: Services.agentAlerts

                delegate: Rectangle {
                    required property var modelData
                    readonly property color sevCol: agentWindow.severityColor(modelData.severity)
                    width: ListView.view.width
                    implicitHeight: alertCol.implicitHeight + 24
                    radius: Theme.radiusMedium
                    color: Theme.surface0
                    border.width: 1
                    border.color: sevCol

                    ColumnLayout {
                        id: alertCol
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                implicitHeight: 20; implicitWidth: sevLbl.implicitWidth + 12
                                radius: 6; color: sevCol
                                Text {
                                    id: sevLbl
                                    anchors.centerIn: parent
                                    text: String(modelData.severity || "info").toUpperCase()
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: 10
                                }
                            }

                            Rectangle {
                                implicitHeight: 20; implicitWidth: catLbl.implicitWidth + 12
                                radius: 6; color: Theme.mantle
                                Text {
                                    id: catLbl
                                    anchors.centerIn: parent
                                    text: modelData.category || "System"
                                    color: Theme.teal
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.title || ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: Theme.fontSizeNormal
                            }

                            Text {
                                text: modelData.detectedAt || ""
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: modelData.summary || ""
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Rectangle {
                            visible: (modelData.evidence || "") !== ""
                            Layout.fillWidth: true
                            implicitHeight: Math.min(110, evTxt.implicitHeight + 14)
                            radius: Theme.radiusSmall
                            color: Theme.mantle
                            clip: true

                            Text {
                                id: evTxt
                                anchors.fill: parent
                                anchors.margins: 7
                                wrapMode: Text.WrapAnywhere
                                text: modelData.evidence || ""
                                color: Theme.subtext
                                font.family: Theme.monospaceFont
                                font.pixelSize: 11
                            }
                        }

                        Rectangle {
                            visible: (modelData.fixCmd || "") !== ""
                            Layout.fillWidth: true
                            implicitHeight: fixTxt.implicitHeight + 12
                            radius: Theme.radiusSmall
                            color: Theme.crust

                            Text {
                                id: fixTxt
                                anchors.fill: parent
                                anchors.margins: 6
                                wrapMode: Text.WrapAnywhere
                                text: "$ " + (modelData.fixCmd || "")
                                color: Theme.green
                                font.family: Theme.monospaceFont
                                font.pixelSize: 11
                            }
                        }

                        Rectangle {
                            visible: (modelData.aiAnalysis || "") !== ""
                            Layout.fillWidth: true
                            implicitHeight: aiTxt.implicitHeight + 16
                            radius: Theme.radiusSmall
                            color: Theme.mantle
                            border.width: 1
                            border.color: Theme.blue

                            Text {
                                id: aiTxt
                                anchors.fill: parent
                                anchors.margins: 8
                                wrapMode: Text.WordWrap
                                text: modelData.aiAnalysis || ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.weight: Theme.fontWeight
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                implicitHeight: 30; implicitWidth: askTxt.implicitWidth + 18
                                radius: Theme.radiusSmall
                                enabled: !Services.agentBusy
                                opacity: enabled ? 1.0 : 0.5
                                color: askM.containsMouse ? Theme.lavender : Theme.blue
                                Text {
                                    id: askTxt
                                    anchors.centerIn: parent
                                    text: "󰚩 Ask Antigravity"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    id: askM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.analyzeAgentAlert(modelData.id)
                                }
                            }

                            Rectangle {
                                visible: (modelData.fixCmd || "") !== ""
                                implicitHeight: 30; implicitWidth: runFixTxt.implicitWidth + 18
                                radius: Theme.radiusSmall
                                color: runFixM.containsMouse ? Theme.green : Theme.surface1
                                Text {
                                    id: runFixTxt
                                    anchors.centerIn: parent
                                    text: "▶ Run Fix in Terminal"
                                    color: runFixM.containsMouse ? Theme.base : Theme.green
                                    font.family: Theme.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    id: runFixM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: agentWindow.runFixInTerminal(modelData.fixCmd)
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                implicitHeight: 30; implicitWidth: disTxt.implicitWidth + 16
                                radius: Theme.radiusSmall
                                color: disM.containsMouse ? Theme.red : Theme.surface1
                                Text {
                                    id: disTxt
                                    anchors.centerIn: parent
                                    text: "Dismiss"
                                    color: disM.containsMouse ? Theme.base : Theme.subtext
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                                MouseArea {
                                    id: disM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Services.dismissAgentAlert(modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
