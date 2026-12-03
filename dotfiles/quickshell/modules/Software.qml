import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../singletons"

FloatingWindow {
    id: softwareWindow
    title: "Software Installer"
    visible: Services.softwareOpen
    implicitWidth: 900
    implicitHeight: 640
    color: Theme.base

    onClosed: Services.softwareOpen = false
    onVisibleChanged: {
        if (visible) {
            paruCheckProc.running = true;
            refreshInstalled();
            Qt.callLater(() => pkgSearchInput.forceActiveFocus());
        }
    }

    property string activeTab: "pacman" // "pacman" | "aur"
    property string queryText: ""
    property bool loading: false
    property bool taskRunning: false
    property bool paruAvailable: true
    property string errorMsg: ""

    property var installedAll: ({})
    property var installedNativeList: []
    property var installedAurList: []
    property var searchResults: []

    readonly property var displayedPackages: {
        if (queryText.trim().length > 0) {
            return searchResults;
        }
        return activeTab === "aur" ? installedAurList : installedNativeList;
    }

    // ---- Background Processes ----
    Process {
        id: paruCheckProc
        command: ["sh", "-c", "command -v paru >/dev/null 2>&1 && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                softwareWindow.paruAvailable = this.text.trim() === "yes";
            }
        }
    }

    Process {
        id: installedAllProc
        command: ["pacman", "-Qq"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].trim();
                    if (p) map[p] = true;
                }
                softwareWindow.installedAll = map;
                if (softwareWindow.queryText.trim().length >= 2) {
                    softwareWindow.runSearch();
                }
            }
        }
    }

    Process {
        id: installedNativeProc
        command: ["pacman", "-Qen"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const parts = line.split(/\s+/);
                    out.push({
                        source: "pacman (installed)",
                        name: parts[0],
                        version: parts[1] || "",
                        desc: "Explicitly installed official repository package",
                        installed: true,
                        votes: -1,
                        maintainer: "",
                        outOfDate: false
                    });
                }
                softwareWindow.installedNativeList = out;
            }
        }
    }

    Process {
        id: installedAurProc
        command: ["pacman", "-Qm"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const parts = line.split(/\s+/);
                    out.push({
                        source: "aur (installed)",
                        name: parts[0],
                        version: parts[1] || "",
                        desc: "Installed AUR / foreign package",
                        installed: true,
                        votes: -1,
                        maintainer: "",
                        outOfDate: false
                    });
                }
                softwareWindow.installedAurList = out;
            }
        }
    }

    // Strict Pacman Repo Search (`pacman -Ss`)
    Process {
        id: pacmanSearchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n");
                const out = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    if (!line || line[0] === " " || line[0] === "\t") continue;
                    const slash = line.indexOf("/");
                    if (slash === -1) continue;
                    const repo = line.slice(0, slash);
                    const rest = line.slice(slash + 1).trim();
                    const parts = rest.split(/\s+/);
                    const name = parts[0] || "";
                    const version = parts[1] || "";
                    const isInstalled = line.indexOf("[installed") !== -1 || !!softwareWindow.installedAll[name];
                    const desc = (i + 1 < lines.length && (lines[i + 1][0] === " " || lines[i + 1][0] === "\t"))
                        ? lines[i + 1].trim()
                        : "";
                    if (name) {
                        out.push({
                            source: repo,
                            name: name,
                            version: version,
                            desc: desc,
                            installed: isInstalled,
                            votes: -1,
                            maintainer: "",
                            outOfDate: false
                        });
                    }
                }
                softwareWindow.searchResults = out.slice(0, 100);
                softwareWindow.loading = false;
            }
        }
        onExited: softwareWindow.loading = false
    }

    // Strict AUR Search (AUR RPC v5 JSON API — returns AUR packages ONLY)
    Process {
        id: aurSearchProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    const raw = Array.isArray(data.results) ? data.results : [];
                    raw.sort((a, b) => (b.Popularity || 0) - (a.Popularity || 0));
                    const out = [];
                    const limit = Math.min(80, raw.length);
                    for (let i = 0; i < limit; i++) {
                        const r = raw[i];
                        out.push({
                            source: "aur",
                            name: r.Name || "",
                            version: r.Version || "",
                            desc: r.Description || "",
                            installed: !!softwareWindow.installedAll[r.Name],
                            votes: r.NumVotes ?? 0,
                            maintainer: r.Maintainer || "orphan",
                            outOfDate: r.OutOfDate !== null && r.OutOfDate !== undefined
                        });
                    }
                    softwareWindow.searchResults = out;
                } catch (e) {
                    softwareWindow.errorMsg = "Failed to query AUR. Check internet connection.";
                    softwareWindow.searchResults = [];
                }
                softwareWindow.loading = false;
            }
        }
        onExited: (code) => {
            if (code !== 0 && softwareWindow.searchResults.length === 0) {
                softwareWindow.errorMsg = "AUR search failed. Check network connection.";
            }
            softwareWindow.loading = false;
        }
    }

    // Interactive Task Runner inside centered floating Alacritty (handles sudo & PKGBUILD prompts cleanly)
    Process {
        id: taskRunnerProc
        onExited: {
            softwareWindow.taskRunning = false;
            softwareWindow.refreshInstalled();
        }
    }

    Timer {
        id: searchDebounce
        interval: 320
        repeat: false
        onTriggered: softwareWindow.runSearch()
    }

    function refreshInstalled() {
        if (!installedAllProc.running) installedAllProc.running = true;
        if (!installedNativeProc.running) installedNativeProc.running = true;
        if (!installedAurProc.running) installedAurProc.running = true;
    }

    function switchTab(tabId) {
        if (activeTab === tabId) return;
        activeTab = tabId;
        searchResults = [];
        errorMsg = "";
        if (queryText.trim().length >= 2) {
            runSearch();
        }
        pkgSearchInput.forceActiveFocus();
    }

    function runSearch() {
        const q = queryText.trim();
        errorMsg = "";
        if (q.length < 2) {
            searchResults = [];
            loading = false;
            return;
        }

        loading = true;
        if (activeTab === "pacman") {
            pacmanSearchProc.command = ["pacman", "-Ss", "--", q];
            pacmanSearchProc.running = true;
        } else {
            const url = "https://aur.archlinux.org/rpc/v5/search/" + encodeURIComponent(q);
            aurSearchProc.command = ["curl", "-fsSL", "--max-time", "8", url];
            aurSearchProc.running = true;
        }
    }

    function runPackageAction(mode, pkgName) {
        if (taskRunning) return;
        taskRunning = true;

        let script = "";
        if (mode === "install-pacman") {
            script = "sudo pacman -S --needed \"$1\"";
        } else if (mode === "remove-pacman") {
            script = "sudo pacman -Rns \"$1\"";
        } else if (mode === "update-pacman") {
            script = "sudo pacman -Syu";
        } else if (mode === "install-aur") {
            script = "paru -S --needed \"$1\"";
        } else if (mode === "remove-aur") {
            script = "paru -Rns \"$1\"";
        } else if (mode === "update-aur") {
            script = "paru -Sua";
        } else if (mode === "snapshot") {
            script = "sudo snapper -c root create -d 'manual-before-update' && sudo snapper -c root list | tail -n 5";
        } else if (mode === "clean-orphans") {
            script = "orphans=$(pacman -Qdtq || true); if [ -n \"$orphans\" ]; then sudo pacman -Rns $orphans; else echo 'No orphan packages found.'; fi";
        }

        const wrapped = script + "; echo; read -rp 'Finished. Press Enter to close...'";
        taskRunnerProc.command = [
            "alacritty", "--title", "Software Task",
            "-e", "bash", "-c", wrapped, "_", pkgName || ""
        ];
        taskRunnerProc.running = true;
    }

    // ---- UI Layout ----
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        // Header + Strict Source Tabs ('Pacman' | 'AUR') + System Update
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                spacing: 1
                Text {
                    text: "Software Installer"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeTitle
                }
                Text {
                    text: softwareWindow.activeTab === "pacman"
                        ? "Searching official Arch repositories only (pacman)"
                        : "Searching Arch User Repository only (AUR)"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Item { Layout.fillWidth: true }

            // 'Pacman' | 'AUR' Segmented Tab Bar
            Rectangle {
                implicitHeight: 36
                implicitWidth: tabBarRow.implicitWidth + 8
                radius: Theme.radiusMedium
                color: Theme.mantle
                border.width: 1
                border.color: Theme.borderSubtle

                RowLayout {
                    id: tabBarRow
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "pacman", label: "󰏖 Pacman" },
                            { id: "aur",    label: "󰣇 AUR" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isCur: softwareWindow.activeTab === modelData.id
                            implicitHeight: 28
                            implicitWidth: tLbl.implicitWidth + 24
                            radius: Theme.radiusSmall
                            color: isCur ? Theme.blue : (tM.containsMouse ? Theme.surface0 : "transparent")

                            Text {
                                id: tLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                color: isCur ? Theme.base : Theme.text
                                font.family: Theme.fontFamily
                                font.weight: isCur ? Font.Bold : Theme.fontWeight
                                font.pixelSize: Theme.fontSizeNormal
                            }

                            MouseArea {
                                id: tM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: softwareWindow.switchTab(modelData.id)
                            }
                        }
                    }
                }
            }

            // Snapper Pre-Update Snapshot button
            Rectangle {
                implicitHeight: 36
                implicitWidth: snapTxt.implicitWidth + 18
                radius: Theme.radiusSmall
                enabled: !softwareWindow.taskRunning
                opacity: enabled ? 1.0 : 0.45
                color: snapM.containsMouse ? Theme.surface1 : Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                Text {
                    id: snapTxt
                    anchors.centerIn: parent
                    text: "󰄄 Snapshot"
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }

                MouseArea {
                    id: snapM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: softwareWindow.runPackageAction("snapshot", "")
                }
            }

            // Clean Orphans button
            Rectangle {
                implicitHeight: 36
                implicitWidth: orphTxt.implicitWidth + 18
                radius: Theme.radiusSmall
                enabled: !softwareWindow.taskRunning
                opacity: enabled ? 1.0 : 0.45
                color: orphM.containsMouse ? Theme.surface1 : Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                Text {
                    id: orphTxt
                    anchors.centerIn: parent
                    text: "󰃢 Orphans"
                    color: Theme.yellow
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }

                MouseArea {
                    id: orphM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: softwareWindow.runPackageAction("clean-orphans", "")
                }
            }

            // Update button scoped to current tab
            Rectangle {
                implicitHeight: 36
                implicitWidth: updTxt.implicitWidth + 20
                radius: Theme.radiusSmall
                enabled: !softwareWindow.taskRunning && (softwareWindow.activeTab === "pacman" || softwareWindow.paruAvailable)
                opacity: enabled ? 1.0 : 0.45
                color: updM.containsMouse ? Theme.surface1 : Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                Text {
                    id: updTxt
                    anchors.centerIn: parent
                    text: softwareWindow.activeTab === "pacman" ? "↻ Update Pacman" : "↻ Update AUR"
                    color: Theme.green
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }

                MouseArea {
                    id: updM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: softwareWindow.runPackageAction(
                        softwareWindow.activeTab === "pacman" ? "update-pacman" : "update-aur",
                        ""
                    )
                }
            }
        }

        // Warning banner if paru is missing on AUR tab
        Rectangle {
            visible: softwareWindow.activeTab === "aur" && !softwareWindow.paruAvailable
            Layout.fillWidth: true
            implicitHeight: 36
            radius: Theme.radiusSmall
            color: Theme.surface0
            border.width: 1
            border.color: Theme.yellow

            Text {
                anchors.centerIn: parent
                text: "paru is not installed (INSTALL_AUR was disabled). AUR search works, but install requires paru."
                color: Theme.yellow
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        // Search Bar
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 42
            radius: Theme.radiusMedium
            color: Theme.surface0
            border.width: 1
            border.color: pkgSearchInput.activeFocus ? Theme.blue : Theme.borderSubtle

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 10

                Text {
                    text: ""
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeNormal
                }

                TextInput {
                    id: pkgSearchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeNormal
                    selectionColor: Theme.blue
                    selectedTextColor: Theme.base

                    onTextChanged: {
                        softwareWindow.queryText = text;
                        if (text.trim().length >= 2) {
                            searchDebounce.restart();
                        } else {
                            searchDebounce.stop();
                            softwareWindow.searchResults = [];
                            softwareWindow.loading = false;
                        }
                    }

                    Keys.onReturnPressed: softwareWindow.runSearch()
                    Keys.onEnterPressed: softwareWindow.runSearch()
                    Keys.onEscapePressed: Services.softwareOpen = false

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: softwareWindow.activeTab === "pacman"
                            ? "Search official Pacman packages (leave empty for installed)..."
                            : "Search AUR packages (leave empty for installed AUR)..."
                        color: Theme.subtext
                        font.family: Theme.fontFamily
                        font.weight: Theme.fontWeight
                        font.pixelSize: Theme.fontSizeNormal
                        visible: !pkgSearchInput.text
                    }
                }

                Text {
                    visible: softwareWindow.loading
                    text: "Searching..."
                    color: Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    visible: pkgSearchInput.text.length > 0 && !softwareWindow.loading
                    text: "✕"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeNormal
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pkgSearchInput.text = "";
                            pkgSearchInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Error message if any
        Text {
            visible: softwareWindow.errorMsg !== ""
            text: softwareWindow.errorMsg
            color: Theme.red
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
        }

        // Section Label
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: softwareWindow.queryText.trim().length > 0
                    ? (softwareWindow.activeTab === "pacman" ? "Pacman Search Results" : "AUR Search Results")
                    : (softwareWindow.activeTab === "pacman" ? "Installed Official Packages" : "Installed AUR Packages")
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.weight: Font.Bold
                font.pixelSize: Theme.fontSizeSmall
            }
            Item { Layout.fillWidth: true }
            Text {
                text: softwareWindow.displayedPackages.length + " packages"
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        // Package List
        ListView {
            id: pkgListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: softwareWindow.displayedPackages

            delegate: Rectangle {
                required property var modelData
                width: pkgListView.width
                implicitHeight: pkgCardCol.implicitHeight + 22
                radius: Theme.radiusMedium
                color: Theme.surface0
                border.width: 1
                border.color: modelData.installed ? Theme.borderStrong : Theme.borderSubtle

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 12

                    ColumnLayout {
                        id: pkgCardCol
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: modelData.name
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.weight: Font.Bold
                                font.pixelSize: Theme.fontSizeNormal
                            }

                            Text {
                                text: modelData.version
                                color: Theme.subtext
                                font.family: Theme.monospaceFont
                                font.pixelSize: Theme.fontSizeSmall
                            }

                            // Source repo / AUR badge
                            Rectangle {
                                implicitHeight: 20
                                implicitWidth: srcBadgeTxt.implicitWidth + 12
                                radius: 6
                                color: Theme.mantle
                                Text {
                                    id: srcBadgeTxt
                                    anchors.centerIn: parent
                                    text: modelData.source
                                    color: softwareWindow.activeTab === "aur" ? Theme.mauve : Theme.blue
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            // Installed badge
                            Rectangle {
                                visible: modelData.installed
                                implicitHeight: 20
                                implicitWidth: instBadgeTxt.implicitWidth + 12
                                radius: 6
                                color: Theme.green
                                Text {
                                    id: instBadgeTxt
                                    anchors.centerIn: parent
                                    text: "Installed"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            // Out-of-date AUR badge
                            Rectangle {
                                visible: modelData.outOfDate
                                implicitHeight: 20
                                implicitWidth: oodTxt.implicitWidth + 12
                                radius: 6
                                color: Theme.yellow
                                Text {
                                    id: oodTxt
                                    anchors.centerIn: parent
                                    text: "Flagged Out-of-Date"
                                    color: Theme.base
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: modelData.votes >= 0
                                text: "★ " + modelData.votes + "  •  " + modelData.maintainer
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: modelData.desc || "No description available."
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // Install / Remove Button
                    Rectangle {
                        readonly property bool canAct: !softwareWindow.taskRunning
                            && (softwareWindow.activeTab === "pacman" || softwareWindow.paruAvailable)
                        implicitWidth: 96
                        implicitHeight: 34
                        radius: Theme.radiusSmall
                        opacity: canAct ? 1.0 : 0.45
                        color: modelData.installed
                            ? (actBtnM.containsMouse ? Theme.red : Theme.surface1)
                            : (actBtnM.containsMouse ? Theme.lavender : Theme.blue)

                        Text {
                            anchors.centerIn: parent
                            text: modelData.installed ? "Remove" : "Install"
                            color: modelData.installed
                                ? (actBtnM.containsMouse ? Theme.base : Theme.red)
                                : Theme.base
                            font.family: Theme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            id: actBtnM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: parent.canAct
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const action = softwareWindow.activeTab === "pacman"
                                    ? (modelData.installed ? "remove-pacman" : "install-pacman")
                                    : (modelData.installed ? "remove-aur" : "install-aur");
                                softwareWindow.runPackageAction(action, modelData.name);
                            }
                        }
                    }
                }
            }
        }

        // Empty State
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: softwareWindow.displayedPackages.length === 0 && !softwareWindow.loading
            text: softwareWindow.queryText.trim().length === 1
                ? "Type at least 2 characters to search..."
                : (softwareWindow.queryText.trim().length >= 2
                    ? "No matching packages found in " + (softwareWindow.activeTab === "pacman" ? "Pacman repos." : "AUR.")
                    : "No packages to display.")
            color: Theme.subtext
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeNormal
        }
    }
}
