import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../singletons"

FloatingWindow {
    id: cheatWindow
    title: "Keybind Explorer"
    visible: Services.cheatsheetOpen
    implicitWidth: 880
    implicitHeight: 620
    color: Theme.base

    onClosed: Services.cheatsheetOpen = false
    onVisibleChanged: {
        if (visible) {
            searchQuery = "";
            cheatSearchInput.text = "";
            reloadExternalConfigs();
            Qt.callLater(() => cheatSearchInput.forceActiveFocus());
        }
    }

    property string activeTab: "All"
    property string searchQuery: ""
    property var alacrittyCustomBinds: []
    property var nvimCustomBinds: []
    property var customExtraTabs: []

    FileView {
        id: alacrittyConfView
        path: Services.homeDir + "/.config/alacritty/alacritty.toml"
        onLoaded: cheatWindow.parseAlacrittyBinds(this.text())
    }

    FileView {
        id: nvimInitView
        path: Services.homeDir + "/.config/nvim/init.lua"
        onLoaded: cheatWindow.parseNvimBinds(this.text())
    }

    FileView {
        id: customTabsView
        path: Services.homeDir + "/.config/hypr/custom-cheatsheet.json"
        onLoaded: cheatWindow.parseCustomTabs(this.text())
    }

    function reloadExternalConfigs() {
        alacrittyConfView.reload();
        nvimInitView.reload();
        customTabsView.reload();
    }

    function parseAlacrittyBinds(raw) {
        const out = [];
        if (!raw) {
            alacrittyCustomBinds = out;
            return;
        }
        const blocks = raw.split("[[keyboard.bindings]]");
        for (let i = 1; i < blocks.length; i++) {
            const b = blocks[i];
            const km = b.match(/key\s*=\s*"([^"]+)"/);
            const mm = b.match(/mods\s*=\s*"([^"]+)"/);
            const am = b.match(/action\s*=\s*"([^"]+)"/);
            const cm = b.match(/chars\s*=\s*"([^"]+)"/);
            if (km) {
                const combo = (mm ? mm[1].replace(/\|/g, " + ") + " + " : "") + km[1];
                out.push({
                    tab: "Alacritty",
                    action: am ? am[1] : (cm ? "Send Chars" : "Custom Binding"),
                    combo: combo,
                    desc: cm ? ("chars: " + cm[1]) : "Configured in alacritty.toml"
                });
            }
        }
        alacrittyCustomBinds = out;
    }

    function parseNvimBinds(raw) {
        const out = [];
        if (!raw) {
            nvimCustomBinds = out;
            return;
        }
        const lines = raw.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/vim\.keymap\.set\(\s*["']([^"']+)["']\s*,\s*["']([^"']+)["']\s*,\s*([^,)]+)/);
            if (m) {
                out.push({
                    tab: "Neovim",
                    action: "User Map (" + m[1] + ")",
                    combo: m[2],
                    desc: m[3].trim()
                });
            }
        }
        nvimCustomBinds = out;
    }

    function parseCustomTabs(raw) {
        try {
            if (!raw || !raw.trim()) {
                customExtraTabs = [];
                return;
            }
            const parsed = JSON.parse(raw);
            customExtraTabs = Array.isArray(parsed) ? parsed : [];
        } catch (e) {
            customExtraTabs = [];
        }
    }

    function isShellBind(bindObj) {
        const val = String(bindObj.value || "");
        return val.indexOf("qs ipc call") !== -1 || val.indexOf("hyprpicker") !== -1;
    }

    readonly property var allTabData: {
        const mod = Services.settings.mainMod || "SUPER";
        const hyprItems = [];
        const shellItems = [];

        const userBinds = Array.isArray(Services.settings.keybinds) ? Services.settings.keybinds : [];
        for (let i = 0; i < userBinds.length; i++) {
            const b = userBinds[i];
            const combo = (b.mod ? (b.mod + " + ") : "") + b.key;
            const entry = {
                tab: isShellBind(b) ? "Quickshell" : "Hyprland",
                action: b.label || b.action,
                combo: combo,
                desc: b.action === "exec" ? (b.value || "") : ("Hyprland dispatcher: " + b.action)
            };
            if (isShellBind(b)) shellItems.push(entry);
            else hyprItems.push(entry);
        }

        // Core Hyprland navigation, screenshots & hardware bindings
        const hyprStatic = [
            { tab: "Hyprland", action: "Focus Window",          combo: mod + " + Arrow Keys",  desc: "Move focus left, right, up, or down" },
            { tab: "Hyprland", action: "Switch Workspace",      combo: mod + " + 1..9",        desc: "Jump directly to workspace 1 through 9" },
            { tab: "Hyprland", action: "Move Window to WS",     combo: mod + " + SHIFT + 1..9",desc: "Send active window to workspace 1..9" },
            { tab: "Hyprland", action: "Move Floating Window",  combo: mod + " + LMB Drag",    desc: "Drag any window with mouse left button" },
            { tab: "Hyprland", action: "Resize Window",         combo: mod + " + RMB Drag",    desc: "Resize window with mouse right button" },
            { tab: "Hyprland", action: "Workspace Swipe",       combo: "3-Finger Swipe",       desc: "Horizontal trackpad swipe between workspaces" },
            { tab: "Hyprland", action: "Region Screenshot",     combo: "Print",                desc: "Select region (grim+slurp) & annotate in Satty" },
            { tab: "Hyprland", action: "Fullscreen Screenshot", combo: "SHIFT + Print",        desc: "Capture full screen & annotate in Satty" },
            { tab: "Hyprland", action: "Volume Up / Down",      combo: "XF86AudioRaise / Lower", desc: "Adjust PipeWire volume + Quickshell OSD" },
            { tab: "Hyprland", action: "Mute Audio / Mic",      combo: "XF86AudioMute / MicMute", desc: "Toggle default sink or microphone mute" },
            { tab: "Hyprland", action: "Display Brightness",    combo: "XF86MonBrightness Up/Down", desc: "Adjust backlight + Quickshell OSD" },
            { tab: "Hyprland", action: "Power Button",          combo: "XF86PowerOff",         desc: "Open Quickshell Power Menu" }
        ];
        for (let i = 0; i < hyprStatic.length; i++) hyprItems.push(hyprStatic[i]);

        // Quickshell bar interactions
        shellItems.push(
            { tab: "Quickshell", action: "Cycle Power Profile",   combo: "Bar Power Pill",       desc: "Click to cycle Power Saver / Balanced / Performance" },
            { tab: "Quickshell", action: "Volume Scroll / Mixer", combo: "Bar Audio Pill",       desc: "Scroll for volume, click to mute, right-click pavucontrol" },
            { tab: "Quickshell", action: "Brightness Scroll",     combo: "Bar Sun Pill",         desc: "Scroll up/down to adjust display brightness" },
            { tab: "Quickshell", action: "Do Not Disturb",        combo: "Right-Click Bell",     desc: "Silence notification toast popups" }
        );

        const alacrittyDefaults = [
            { tab: "Alacritty", action: "Copy Selection",      combo: "CTRL + SHIFT + C",     desc: "Copy selected terminal text to clipboard" },
            { tab: "Alacritty", action: "Paste Clipboard",     combo: "CTRL + SHIFT + V",     desc: "Paste from Wayland clipboard" },
            { tab: "Alacritty", action: "Search Scrollback",   combo: "CTRL + SHIFT + F",     desc: "Interactive forward search in scrollback" },
            { tab: "Alacritty", action: "Vi Mode (Select/Nav)",combo: "CTRL + SHIFT + Space", desc: "Navigate and copy scrollback with Vi motions" },
            { tab: "Alacritty", action: "Increase / Decrease Font", combo: "CTRL + + / -",    desc: "Zoom terminal font size temporarily" },
            { tab: "Alacritty", action: "Reset Font Size",     combo: "CTRL + 0",             desc: "Restore configured Alacritty font size" },
            { tab: "Alacritty", action: "New Terminal Window", combo: "CTRL + SHIFT + N",     desc: "Spawn another Alacritty window" }
        ].concat(alacrittyCustomBinds);

        const nvimDefaults = [
            { tab: "Neovim", action: "Normal / Command Mode", combo: "Esc",               desc: "Return from Insert/Visual to Normal mode" },
            { tab: "Neovim", action: "Save File",             combo: ":w",                desc: "Write current buffer to disk" },
            { tab: "Neovim", action: "Quit / Save & Quit",    combo: ":q / :wq",          desc: "Close window or write and exit" },
            { tab: "Neovim", action: "System Clipboard",      combo: "y / p",             desc: "Synced with Wayland clipboard (unnamedplus)" },
            { tab: "Neovim", action: "Search / Clear Highlight", combo: "/pattern / :noh", desc: "Case-smart search in buffer" },
            { tab: "Neovim", action: "Split Right / Below",   combo: ":vsp / :sp",        desc: "Open vertical or horizontal split" },
            { tab: "Neovim", action: "Switch Split Window",   combo: "CTRL + W + h/j/k/l",desc: "Move cursor between Neovim splits" },
            { tab: "Neovim", action: "Undo / Redo",           combo: "u / CTRL + R",      desc: "Persistent undo across sessions (undofile)" }
        ].concat(nvimCustomBinds);

        const appsDefaults = [
            { tab: "Apps", action: "Brave: New Tab / Close",   combo: "CTRL + T / CTRL + W",  desc: "Open or close browser tab" },
            { tab: "Apps", action: "Brave: Reopen Closed Tab", combo: "CTRL + SHIFT + T",     desc: "Restore last closed tab" },
            { tab: "Apps", action: "Brave: Address / Find",    combo: "CTRL + L / CTRL + F",  desc: "Focus URL bar or find in page" },
            { tab: "Apps", action: "Nautilus: New Tab / Folder", combo: "CTRL + T / CTRL + SHIFT + N", desc: "Manage tabs or create folder" },
            { tab: "Apps", action: "Nautilus: Hidden Files",   combo: "CTRL + H",             desc: "Toggle dotfiles visibility" },
            { tab: "Apps", action: "Nautilus: Path Bar",       combo: "CTRL + L",             desc: "Type or copy current directory path" },
            { tab: "Apps", action: "VLC: Play / Pause / Full", combo: "Space / F",            desc: "Toggle playback or fullscreen video" },
            { tab: "Apps", action: "VLC: Seek / Volume",       combo: "Arrow Keys",           desc: "Left/Right seek, Up/Down adjust volume" }
        ];

        const groups = {
            "Hyprland":   hyprItems,
            "Quickshell": shellItems,
            "Alacritty":  alacrittyDefaults,
            "Neovim":     nvimDefaults,
            "Apps":       appsDefaults
        };

        for (let i = 0; i < customExtraTabs.length; i++) {
            const ct = customExtraTabs[i];
            if (!ct || !ct.tab || !Array.isArray(ct.items)) continue;
            if (!groups[ct.tab]) groups[ct.tab] = [];
            for (let j = 0; j < ct.items.length; j++) {
                const it = ct.items[j];
                if (!it || !it.action) continue;
                groups[ct.tab].push({
                    tab: ct.tab,
                    action: it.action || "",
                    combo: it.combo || "",
                    desc: it.desc || ""
                });
            }
        }
        return groups;
    }

    readonly property var tabNames: {
        const names = ["All", "Hyprland", "Quickshell", "Alacritty", "Neovim", "Apps"];
        for (const k in allTabData) {
            if (names.indexOf(k) === -1) names.push(k);
        }
        return names;
    }

    readonly property var filteredBinds: {
        const q = searchQuery.trim().toLowerCase();
        let pool = [];
        if (activeTab === "All") {
            for (let i = 1; i < tabNames.length; i++) {
                const arr = allTabData[tabNames[i]] || [];
                pool = pool.concat(arr);
            }
        } else {
            pool = allTabData[activeTab] || [];
        }

        if (!q) return pool;
        const out = [];
        for (let i = 0; i < pool.length; i++) {
            const item = pool[i];
            if (item.action.toLowerCase().indexOf(q) !== -1
                || item.combo.toLowerCase().indexOf(q) !== -1
                || item.desc.toLowerCase().indexOf(q) !== -1
                || item.tab.toLowerCase().indexOf(q) !== -1) {
                out.push(item);
            }
        }
        return out;
    }

    function splitComboTokens(comboStr) {
        return String(comboStr || "")
            .split(/\s*\+\s*/)
            .map((t) => t.trim())
            .filter((t) => t.length > 0);
    }

    // ---- UI Layout ----
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        Keys.onEscapePressed: Services.cheatsheetOpen = false

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                spacing: 1
                Text {
                    text: "Keybind Explorer"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeTitle
                }
                Text {
                    text: "Live shortcuts across Hyprland, Quickshell, terminal, editor, and apps"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: cheatWindow.filteredBinds.length + " shortcuts"
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        // Category Tabs
        Flickable {
            Layout.fillWidth: true
            implicitHeight: 38
            contentWidth: tabStrip.implicitWidth
            clip: true

            RowLayout {
                id: tabStrip
                spacing: 6

                Repeater {
                    model: cheatWindow.tabNames
                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool isCur: cheatWindow.activeTab === modelData
                        implicitHeight: 34
                        implicitWidth: kTabTxt.implicitWidth + 24
                        radius: Theme.radiusSmall
                        color: isCur ? Theme.blue : (kTabM.containsMouse ? Theme.surface1 : Theme.surface0)
                        border.width: 1
                        border.color: isCur ? Theme.blue : Theme.borderSubtle

                        Text {
                            id: kTabTxt
                            anchors.centerIn: parent
                            text: modelData
                            color: isCur ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.weight: isCur ? Font.Bold : Theme.fontWeight
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            id: kTabM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cheatWindow.activeTab = modelData
                        }
                    }
                }
            }
        }

        // Search Input
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40
            radius: Theme.radiusMedium
            color: Theme.surface0
            border.width: 1
            border.color: cheatSearchInput.activeFocus ? Theme.blue : Theme.borderSubtle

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
                    id: cheatSearchInput
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.weight: Theme.fontWeight
                    font.pixelSize: Theme.fontSizeNormal
                    selectionColor: Theme.blue
                    selectedTextColor: Theme.base

                    onTextChanged: cheatWindow.searchQuery = text
                    Keys.onEscapePressed: Services.cheatsheetOpen = false

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Filter shortcuts by action, key, or command..."
                        color: Theme.subtext
                        font.family: Theme.fontFamily
                        font.weight: Theme.fontWeight
                        font.pixelSize: Theme.fontSizeNormal
                        visible: !cheatSearchInput.text
                    }
                }

                Text {
                    visible: cheatSearchInput.text.length > 0
                    text: "✕"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            cheatSearchInput.text = "";
                            cheatSearchInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Shortcuts List
        ListView {
            id: bindListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: cheatWindow.filteredBinds

            delegate: Rectangle {
                required property var modelData
                width: bindListView.width
                implicitHeight: rowLayout.implicitHeight + 18
                radius: Theme.radiusMedium
                color: Theme.surface0
                border.width: 1
                border.color: Theme.borderSubtle

                RowLayout {
                    id: rowLayout
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 12

                    // Category badge (shown on 'All' tab)
                    Rectangle {
                        visible: cheatWindow.activeTab === "All"
                        implicitWidth: 88
                        implicitHeight: 24
                        radius: 6
                        color: Theme.mantle
                        Text {
                            anchors.centerIn: parent
                            text: modelData.tab
                            color: Theme.teal
                            font.family: Theme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: 10
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: modelData.action
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            visible: (modelData.desc || "") !== ""
                            text: modelData.desc || ""
                            color: Theme.subtext
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    // Keycap Pills
                    RowLayout {
                        spacing: 4
                        Repeater {
                            model: cheatWindow.splitComboTokens(modelData.combo)
                            delegate: Rectangle {
                                required property string modelData
                                implicitHeight: 26
                                implicitWidth: keyCapTxt.implicitWidth + 14
                                radius: 6
                                color: Theme.mantle
                                border.width: 1
                                border.color: Theme.borderStrong

                                Text {
                                    id: keyCapTxt
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: Theme.blue
                                    font.family: Theme.monospaceFont
                                    font.weight: Font.Bold
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: cheatWindow.filteredBinds.length === 0
            text: "No matching keybinds in '" + cheatWindow.activeTab + "'."
            color: Theme.subtext
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeNormal
        }
    }
}
