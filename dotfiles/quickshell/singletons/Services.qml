pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Notifications

QtObject {
    id: root

    // Global Shell UI State
    property bool launcherOpen: false
    property string launcherMode: "apps" // "apps" | "clipboard"
    property bool notificationsOpen: false
    property bool powerMenuOpen: false
    property bool settingsOpen: false
    property bool softwareOpen: false
    property bool controlCenterOpen: false
    property bool cheatsheetOpen: false
    property bool agentOpen: false
    property bool doNotDisturb: false
    property bool recordingActive: false
    property string batteryThresholdPath: ""
    property int batteryThresholdValue: 100

    // OSD State
    property bool osdVisible: false
    property string osdKind: "volume" // "volume" | "brightness"

    // Brightness State (0..100)
    property int brightnessPercent: 100

    // Notification Toast Tracking
    property var toastIds: []

    // Status message for Settings window
    property string settingsStatus: ""

    function closeAllPopups() {
        launcherOpen = false;
        notificationsOpen = false;
        powerMenuOpen = false;
        controlCenterOpen = false;
        cheatsheetOpen = false;
    }

    function toggleAgent() {
        closeAllPopups();
        agentOpen = !agentOpen;
    }

    function toggleLauncher(mode) {
        const targetMode = mode || "apps";
        if (launcherOpen && launcherMode === targetMode) {
            launcherOpen = false;
        } else {
            notificationsOpen = false;
            powerMenuOpen = false;
            launcherMode = targetMode;
            launcherOpen = true;
        }
    }

    function toggleNotifications() {
        const next = !notificationsOpen;
        closeAllPopups();
        notificationsOpen = next;
    }

    function togglePowerMenu() {
        const next = !powerMenuOpen;
        closeAllPopups();
        powerMenuOpen = next;
    }

    function toggleSettings() {
        closeAllPopups();
        settingsOpen = !settingsOpen;
    }

    function toggleSoftware() {
        closeAllPopups();
        softwareOpen = !softwareOpen;
    }

    function toggleControlCenter() {
        const next = !controlCenterOpen;
        closeAllPopups();
        controlCenterOpen = next;
    }

    function toggleCheatsheet() {
        const next = !cheatsheetOpen;
        closeAllPopups();
        cheatsheetOpen = next;
    }

    // ---- Hyprland + Theme Settings Persistence ----
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string settingsJsonPath: homeDir + "/.config/hypr/settings.json"
    readonly property string overridesLuaPath: homeDir + "/.config/hypr/user-overrides.lua"

    function defaultSettings() {
        return {
            themePreset: "gruvbox-material",
            accentName: "blue",
            gapsIn: 6,
            gapsOut: 10,
            borderSize: 2,
            rounding: 12,
            roundingPower: 2.0,
            interfaceFont: "Inter",
            interfaceFontWeight: "Medium",
            interfaceFontSize: 10,
            documentFont: "Source Serif 4",
            documentFontWeight: "Regular",
            documentFontSize: 11,
            monospaceFont: "GeistMono Nerd Font",
            monospaceFontWeight: "Regular",
            monospaceFontSize: 11,
            nerdFont: "GeistMono Nerd Font",
            nerdFontWeight: "Regular",
            activeOpacity: 1.0,
            inactiveOpacity: 0.96,
            blurEnabled: true,
            blurSize: 6,
            blurPasses: 2,
            animationsEnabled: true,
            layout: "dwindle",
            kbLayout: "us",
            sensitivity: 0.0,
            followMouse: 1,
            naturalScroll: true,
            tapToClick: true,
            disableWhileTyping: true,
            workspaceSwipe: true,
            monitorScale: "1",
            nightLightEnabled: false,
            nightLightTemp: 4500,
            wallpaperPath: "",
            mainMod: "SUPER",
            terminal: "alacritty",
            fileManager: "nautilus",
            browser: "brave",
            keybinds: [
                { id: "terminal",      label: "Terminal",           mod: "SUPER",       key: "Return", action: "exec",       value: "alacritty" },
                { id: "launcher",      label: "App Launcher",       mod: "SUPER",       key: "Space",  action: "exec",       value: "qs ipc call shell toggleLauncher" },
                { id: "clipboard",     label: "Clipboard History",  mod: "SUPER",       key: "V",      action: "exec",       value: "qs ipc call shell toggleClipboard" },
                { id: "notifications", label: "Notification Panel", mod: "SUPER",       key: "N",      action: "exec",       value: "qs ipc call shell toggleNotifications" },
                { id: "controlcenter", label: "Control Center",     mod: "SUPER",       key: "C",      action: "exec",       value: "qs ipc call shell toggleControlCenter" },
                { id: "cheatsheet",    label: "Keybind Cheatsheet", mod: "SUPER SHIFT", key: "slash",  action: "exec",       value: "qs ipc call shell toggleCheatsheet" },
                { id: "agent",         label: "Agent Diagnostics",  mod: "SUPER",       key: "A",      action: "exec",       value: "qs ipc call shell toggleAgent" },
                { id: "colorpicker",   label: "Color Picker",       mod: "SUPER SHIFT", key: "C",      action: "exec",       value: "sh -c 'c=$(hyprpicker -a) && [ -n \"$c\" ] && notify-send \"Color Copied\" \"$c\"'" },
                { id: "recorder",      label: "Screen Recording",   mod: "SUPER SHIFT", key: "R",      action: "exec",       value: "qs ipc call shell toggleRecording" },
                { id: "settings",      label: "Hyprland Settings",  mod: "SUPER",       key: "comma",  action: "exec",       value: "qs ipc call shell toggleSettings" },
                { id: "software",      label: "Software Installer", mod: "SUPER",       key: "I",      action: "exec",       value: "qs ipc call shell toggleSoftware" },
                { id: "powermenu",     label: "Power Menu",         mod: "SUPER",       key: "Escape", action: "exec",       value: "qs ipc call shell togglePowerMenu" },
                { id: "files",         label: "File Explorer",      mod: "SUPER",       key: "E",      action: "exec",       value: "nautilus" },
                { id: "browser",       label: "Web Browser",        mod: "SUPER",       key: "B",      action: "exec",       value: "brave" },
                { id: "lock",          label: "Lock Screen",        mod: "SUPER",       key: "L",      action: "exec",       value: "hyprlock" },
                { id: "close",         label: "Close Window",       mod: "SUPER",       key: "Q",      action: "close",      value: "" },
                { id: "fullscreen",    label: "Toggle Fullscreen",  mod: "SUPER",       key: "F",      action: "fullscreen", value: "" },
                { id: "float",         label: "Toggle Floating",    mod: "SUPER",       key: "T",      action: "float",      value: "" },
                { id: "pseudo",        label: "Toggle Pseudotile",  mod: "SUPER",       key: "P",      action: "pseudo",     value: "" },
                { id: "exit",          label: "Exit Hyprland",      mod: "SUPER SHIFT", key: "M",      action: "exit",       value: "" }
            ]
        };
    }

    property var settings: defaultSettings()
    property bool _suppressReloadSave: false

    property FileView _settingsFile: FileView {
        path: root.settingsJsonPath
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            if (!root._suppressReloadSave) {
                this.reload();
                root.loadSettingsFromFile();
            }
        }
    }

    property FileView _overridesFile: FileView {
        path: root.overridesLuaPath
    }

    property FileView _fontconfigFile: FileView {
        path: root.homeDir + "/.config/fontconfig/fonts.conf"
    }

    property FileView _gtk3File: FileView {
        path: root.homeDir + "/.config/gtk-3.0/settings.ini"
    }

    property FileView _gtk4File: FileView {
        path: root.homeDir + "/.config/gtk-4.0/settings.ini"
    }

    property FileView _qt5File: FileView {
        path: root.homeDir + "/.config/qt5ct/qt5ct.conf"
    }

    property FileView _qt6File: FileView {
        path: root.homeDir + "/.config/qt6ct/qt6ct.conf"
    }

    property FileView _alacrittyFile: FileView {
        path: root.homeDir + "/.config/alacritty/alacritty.toml"
    }

    property Timer _saveTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: root.persistSettings(false)
    }

    function loadSettingsFromFile() {
        try {
            const raw = _settingsFile.text();
            if (raw && raw.trim().length > 0) {
                const parsed = JSON.parse(raw);
                const merged = defaultSettings();
                for (const k in parsed) {
                    merged[k] = parsed[k];
                }
                settings = merged;
            }
        } catch (e) {
            settings = defaultSettings();
        }
        Theme.presetId = settings.themePreset || "gruvbox-material";
        Theme.accentName = settings.accentName || "blue";
        Theme.interfaceFont = settings.interfaceFont || "Inter";
        Theme.interfaceFontWeight = settings.interfaceFontWeight || "Medium";
        Theme.documentFont = settings.documentFont || "Source Serif 4";
        Theme.documentFontWeight = settings.documentFontWeight || "Regular";
        Theme.monospaceFont = settings.monospaceFont || "GeistMono Nerd Font";
        Theme.monospaceFontWeight = settings.monospaceFontWeight || "Regular";
        Theme.nerdFont = settings.nerdFont || "GeistMono Nerd Font";
        Theme.nerdFontWeight = settings.nerdFontWeight || "Regular";
    }

    // ---- Installed System Font Discovery (fc-list grouped by family -> weights) ----
    property var installedFontFamilies: []
    property var installedFontStylesMap: ({})

    property Process _fontScanner: Process {
        command: ["fc-list", "--format=%{family[0]}|%{style[0]}\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (!line) continue;
                    const sep = line.indexOf("|");
                    if (sep === -1) continue;
                    const fam = line.slice(0, sep).trim();
                    const sty = line.slice(sep + 1).trim();
                    if (!fam) continue;
                    if (!map[fam]) map[fam] = [];
                    if (sty && map[fam].indexOf(sty) === -1) {
                        map[fam].push(sty);
                    }
                }
                const families = Object.keys(map).sort((a, b) => a.localeCompare(b));
                for (let i = 0; i < families.length; i++) {
                    const f = families[i];
                    if (map[f].length === 0) {
                        map[f] = ["Regular"];
                    } else {
                        map[f].sort((a, b) => {
                            const wa = Theme.cssWeightFromStyle(a);
                            const wb = Theme.cssWeightFromStyle(b);
                            if (wa !== wb) return wa - wb;
                            const ia = Theme.isItalicStyle(a) ? 1 : 0;
                            const ib = Theme.isItalicStyle(b) ? 1 : 0;
                            if (ia !== ib) return ia - ib;
                            return a.localeCompare(b);
                        });
                    }
                }
                root.installedFontStylesMap = map;
                root.installedFontFamilies = families;
            }
        }
    }

    function refreshInstalledFonts() {
        if (!_fontScanner.running) {
            _fontScanner.running = true;
        }
    }

    function stylesForFamily(family) {
        const list = installedFontStylesMap[family];
        if (list && list.length > 0) return list;
        return ["Regular", "Medium", "SemiBold", "Bold"];
    }

    function pangoFontString(family, weight, size) {
        const w = String(weight || "Regular").trim();
        if (!w || w.toLowerCase() === "regular" || w.toLowerCase() === "normal") {
            return family + " " + size;
        }
        return family + " " + w + " " + size;
    }

    function xmlEscape(s) {
        return String(s ?? "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;");
    }

    function buildFontconfigXml(s) {
        const ui = xmlEscape(s.interfaceFont || "Inter");
        const doc = xmlEscape(s.documentFont || "Source Serif 4");
        const mono = xmlEscape(s.monospaceFont || "GeistMono Nerd Font");
        const nerd = xmlEscape(s.nerdFont || "GeistMono Nerd Font");

        return [
            "<?xml version=\"1.0\"?>",
            "<!DOCTYPE fontconfig SYSTEM \"urn:fontconfig:fonts.dtd\">",
            "<fontconfig>",
            "  <!-- Auto-managed by Quickshell Settings: Interface & Document fall back to Nerd Font for icons only -->",
            "  <match target=\"pattern\">",
            "    <test name=\"family\" compare=\"eq\"><string>" + ui + "</string></test>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>" + nerd + "</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Symbols Nerd Font</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Noto Color Emoji</string></edit>",
            "  </match>",
            "  <alias><family>sans-serif</family><prefer><family>" + ui + "</family><family>Noto Sans</family><family>" + nerd + "</family><family>Symbols Nerd Font</family><family>Noto Color Emoji</family></prefer></alias>",
            "  <match target=\"pattern\">",
            "    <test name=\"family\" compare=\"eq\"><string>" + doc + "</string></test>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>" + nerd + "</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Symbols Nerd Font</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Noto Color Emoji</string></edit>",
            "  </match>",
            "  <alias><family>serif</family><prefer><family>" + doc + "</family><family>Noto Serif</family><family>" + nerd + "</family><family>Symbols Nerd Font</family><family>Noto Color Emoji</family></prefer></alias>",
            "  <match target=\"pattern\">",
            "    <test name=\"family\" compare=\"eq\"><string>" + mono + "</string></test>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>" + nerd + "</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Symbols Nerd Font Mono</string></edit>",
            "    <edit name=\"family\" mode=\"append\" binding=\"weak\"><string>Noto Color Emoji</string></edit>",
            "  </match>",
            "  <alias><family>monospace</family><prefer><family>" + mono + "</family><family>Noto Sans Mono</family><family>" + nerd + "</family><family>Symbols Nerd Font Mono</family><family>Noto Color Emoji</family></prefer></alias>",
            "</fontconfig>\n"
        ].join("\n");
    }

    function tomlStr(s) {
        return "\"" + String(s ?? "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    function buildAlacrittyToml(s) {
        const mono = s.monospaceFont || "GeistMono Nerd Font";
        const monoWt = s.monospaceFontWeight || "Regular";
        const nerd = s.nerdFont || "GeistMono Nerd Font";
        const nerdWt = s.nerdFontWeight || "Regular";
        const monoSz = Number(s.monospaceFontSize || 11);
        // Symbols-only Nerd Fonts lack ASCII letters, so pair them via fontconfig fallback on monospaceFont
        const useMonoDirect = nerd.indexOf("Symbols Nerd Font") === 0;
        const terminalFamily = useMonoDirect ? mono : nerd;
        const terminalStyle = useMonoDirect ? monoWt : nerdWt;

        return [
            "# Auto-managed by Quickshell Settings",
            "",
            "[general]",
            "live_config_reload = true",
            "",
            "[window]",
            "padding = { x = 12, y = 10 }",
            "opacity = 0.95",
            "dynamic_title = true",
            "",
            "[font]",
            "size = " + monoSz,
            "",
            "[font.normal]",
            "family = " + tomlStr(terminalFamily),
            "style = " + tomlStr(terminalStyle),
            "",
            "[font.bold]",
            "family = " + tomlStr(terminalFamily),
            "style = \"Bold\"",
            "",
            "[font.italic]",
            "family = " + tomlStr(terminalFamily),
            "style = \"Italic\"",
            "",
            "[colors.primary]",
            "background = " + tomlStr(Theme.base),
            "foreground = " + tomlStr(Theme.text),
            "",
            "[colors.cursor]",
            "text = " + tomlStr(Theme.base),
            "cursor = " + tomlStr(Theme.lavender),
            "",
            "[colors.normal]",
            "black = " + tomlStr(Theme.surface1),
            "red = " + tomlStr(Theme.red),
            "green = " + tomlStr(Theme.green),
            "yellow = " + tomlStr(Theme.yellow),
            "blue = " + tomlStr(Theme.blue),
            "magenta = " + tomlStr(Theme.mauve),
            "cyan = " + tomlStr(Theme.teal),
            "white = " + tomlStr(Theme.text),
            "",
            "[colors.bright]",
            "black = " + tomlStr(Theme.surface2),
            "red = " + tomlStr(Theme.red),
            "green = " + tomlStr(Theme.green),
            "yellow = " + tomlStr(Theme.yellow),
            "blue = " + tomlStr(Theme.blue),
            "magenta = " + tomlStr(Theme.mauve),
            "cyan = " + tomlStr(Theme.teal),
            "white = " + tomlStr(Theme.subtext),
            ""
        ].join("\n");
    }

    function applyFontSettings() {
        const ui = settings.interfaceFont || "Inter";
        const uiWt = settings.interfaceFontWeight || "Medium";
        const uiSz = Number(settings.interfaceFontSize || 10);
        const doc = settings.documentFont || "Source Serif 4";
        const docWt = settings.documentFontWeight || "Regular";
        const docSz = Number(settings.documentFontSize || 11);
        const mono = settings.monospaceFont || "GeistMono Nerd Font";
        const monoWt = settings.monospaceFontWeight || "Regular";
        const monoSz = Number(settings.monospaceFontSize || 11);
        const nerd = settings.nerdFont || "GeistMono Nerd Font";
        const nerdWt = settings.nerdFontWeight || "Regular";

        Theme.interfaceFont = ui;
        Theme.interfaceFontWeight = uiWt;
        Theme.documentFont = doc;
        Theme.documentFontWeight = docWt;
        Theme.monospaceFont = mono;
        Theme.monospaceFontWeight = monoWt;
        Theme.nerdFont = nerd;
        Theme.nerdFontWeight = nerdWt;

        _fontconfigFile.setText(buildFontconfigXml(settings));
        _alacrittyFile.setText(buildAlacrittyToml(settings));

        const uiPango = pangoFontString(ui, uiWt, uiSz);
        const docPango = pangoFontString(doc, docWt, docSz);
        const monoPango = pangoFontString(mono, monoWt, monoSz);

        const gtkIni = [
            "[Settings]",
            "gtk-application-prefer-dark-theme=1",
            "gtk-theme-name=adw-gtk3-dark",
            "gtk-icon-theme-name=Papirus-Dark",
            "gtk-cursor-theme-name=Adwaita",
            "gtk-cursor-theme-size=24",
            "gtk-font-name=" + uiPango,
            ""
        ].join("\n");
        _gtk3File.setText(gtkIni);
        _gtk4File.setText(gtkIni);

        const uiQtWt = Theme.cssWeightFromStyle(uiWt);
        const uiQtItal = Theme.isItalicStyle(uiWt) ? 1 : 0;
        const monoQtWt = Theme.cssWeightFromStyle(monoWt);
        const monoQtItal = Theme.isItalicStyle(monoWt) ? 1 : 0;

        const qtConf = [
            "[Appearance]",
            "icon_theme=Papirus-Dark",
            "style=Fusion",
            "standard_dialogs=xdgdesktopportal",
            "",
            "[Fonts]",
            "fixed=\"" + mono + "," + monoSz + ",-1,5," + monoQtWt + "," + monoQtItal + ",0,0,0,0,0,0,0,0,0,1\"",
            "general=\"" + ui + "," + uiSz + ",-1,5," + uiQtWt + "," + uiQtItal + ",0,0,0,0,0,0,0,0,0,1\"",
            ""
        ].join("\n");
        _qt5File.setText(qtConf);
        _qt6File.setText(qtConf);

        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "font-name", uiPango]);
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "document-font-name", docPango]);
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "monospace-font-name", monoPango]);
        Quickshell.execDetached(["fc-cache", "-f"]);

        persistSettings(false);
        settingsStatus = "Fonts applied";
    }

    function luaStr(s) {
        return "\"" + String(s ?? "").replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    function buildLuaOverrides(s) {
        const accentHex = Theme.stripHash(Theme.accent);
        const secondHex = Theme.stripHash(Theme.mauve);
        const baseHex = Theme.stripHash(Theme.base);
        const inactiveHex = Theme.stripHash(Theme.surface1);

        const lines = [
            "-- Auto-generated by Quickshell Settings",
            "return {",
            "    themePreset = " + luaStr(s.themePreset) + ",",
            "    accentHex = " + luaStr(accentHex) + ",",
            "    secondaryHex = " + luaStr(secondHex) + ",",
            "    baseHex = " + luaStr(baseHex) + ",",
            "    inactiveBorderHex = " + luaStr(inactiveHex) + ",",
            "    gapsIn = " + Number(s.gapsIn) + ",",
            "    gapsOut = " + Number(s.gapsOut) + ",",
            "    borderSize = " + Number(s.borderSize) + ",",
            "    rounding = " + Number(s.rounding) + ",",
            "    roundingPower = " + Number(s.roundingPower ?? 2.0).toFixed(1) + ",",
            "    activeOpacity = " + Number(s.activeOpacity).toFixed(2) + ",",
            "    inactiveOpacity = " + Number(s.inactiveOpacity).toFixed(2) + ",",
            "    blurEnabled = " + (s.blurEnabled ? "true" : "false") + ",",
            "    blurSize = " + Number(s.blurSize) + ",",
            "    blurPasses = " + Number(s.blurPasses) + ",",
            "    animationsEnabled = " + (s.animationsEnabled ? "true" : "false") + ",",
            "    layout = " + luaStr(s.layout) + ",",
            "    kbLayout = " + luaStr(s.kbLayout) + ",",
            "    sensitivity = " + Number(s.sensitivity).toFixed(2) + ",",
            "    followMouse = " + Number(s.followMouse) + ",",
            "    naturalScroll = " + (s.naturalScroll ? "true" : "false") + ",",
            "    tapToClick = " + (s.tapToClick ? "true" : "false") + ",",
            "    disableWhileTyping = " + (s.disableWhileTyping ? "true" : "false") + ",",
            "    workspaceSwipe = " + (s.workspaceSwipe ? "true" : "false") + ",",
            "    monitorScale = " + luaStr(s.monitorScale) + ",",
            "    mainMod = " + luaStr(s.mainMod) + ",",
            "    terminal = " + luaStr(s.terminal) + ",",
            "    fileManager = " + luaStr(s.fileManager) + ",",
            "    browser = " + luaStr(s.browser) + ",",
            "    keybinds = {"
        ];

        const binds = Array.isArray(s.keybinds) ? s.keybinds : [];
        for (let i = 0; i < binds.length; i++) {
            const b = binds[i];
            lines.push(
                "        { mod = " + luaStr(b.mod) +
                ", key = " + luaStr(b.key) +
                ", action = " + luaStr(b.action) +
                ", value = " + luaStr(b.value) + " },"
            );
        }
        lines.push("    },");
        lines.push("}");
        return lines.join("\n") + "\n";
    }

    function applyHyprKeyword(keyword, val) {
        Quickshell.execDetached(["hyprctl", "keyword", keyword, String(val)]);
    }

    function applyThemeKeywords() {
        const accentHex = Theme.stripHash(Theme.accent);
        const secondHex = Theme.stripHash(Theme.mauve);
        const inactiveHex = Theme.stripHash(Theme.surface1);
        const baseHex = Theme.stripHash(Theme.base);
        applyHyprKeyword("general:col.active_border", "rgba(" + accentHex + "ee) rgba(" + secondHex + "ee) 45deg");
        applyHyprKeyword("general:col.inactive_border", "rgba(" + inactiveHex + "aa)");
        applyHyprKeyword("misc:background_color", "rgb(" + baseHex + ")");
    }

    readonly property var _keywordMap: ({
        "gapsIn": "general:gaps_in",
        "gapsOut": "general:gaps_out",
        "borderSize": "general:border_size",
        "rounding": "decoration:rounding",
        "roundingPower": "decoration:rounding_power",
        "activeOpacity": "decoration:active_opacity",
        "inactiveOpacity": "decoration:inactive_opacity",
        "blurEnabled": "decoration:blur:enabled",
        "blurSize": "decoration:blur:size",
        "blurPasses": "decoration:blur:passes",
        "animationsEnabled": "animations:enabled",
        "layout": "general:layout",
        "kbLayout": "input:kb_layout",
        "sensitivity": "input:sensitivity",
        "followMouse": "input:follow_mouse",
        "naturalScroll": "input:touchpad:natural_scroll",
        "tapToClick": "input:touchpad:tap_to_click",
        "disableWhileTyping": "input:touchpad:disable_while_typing"
    })

    function setSetting(key, val, immediateReload) {
        const copy = Object.assign({}, settings);
        copy[key] = val;
        settings = copy;

        if (key === "themePreset") {
            Theme.presetId = val;
            applyThemeKeywords();
            _alacrittyFile.setText(buildAlacrittyToml(settings));
        } else if (key === "accentName") {
            Theme.accentName = val;
            applyThemeKeywords();
            _alacrittyFile.setText(buildAlacrittyToml(settings));
        } else if (key === "nightLightEnabled" || key === "nightLightTemp") {
            applyNightLight();
        } else if (_keywordMap[key]) {
            applyHyprKeyword(_keywordMap[key], val);
        }

        if (immediateReload) {
            persistSettings(true);
        } else {
            settingsStatus = "Applied live";
            _saveTimer.restart();
        }
    }

    function setKeybinds(newList) {
        const copy = Object.assign({}, settings);
        copy.keybinds = newList;
        settings = copy;
        persistSettings(true);
    }

    function persistSettings(reloadHyprland) {
        _suppressReloadSave = true;
        _settingsFile.setText(JSON.stringify(settings, null, 2) + "\n");
        _overridesFile.setText(buildLuaOverrides(settings));
        Qt.callLater(() => { _suppressReloadSave = false; });

        if (reloadHyprland) {
            Quickshell.execDetached(["hyprctl", "reload"]);
            settingsStatus = "Saved & reloaded";
        } else {
            settingsStatus = "Saved";
        }
    }

    function resetAllSettings() {
        settings = defaultSettings();
        Theme.presetId = settings.themePreset;
        Theme.accentName = settings.accentName;
        applyFontSettings();
        persistSettings(true);
        settingsStatus = "Reset to defaults";
    }

    // ---- PipeWire Audio ----
    property PwObjectTracker _pwTracker: PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: audioSink?.audio?.muted ?? false
    readonly property int volumePercent: Math.round(((audioSink?.audio?.volume ?? 0) * 100))

    function toggleMute() {
        if (audioSink?.audio) {
            audioSink.audio.muted = !audioSink.audio.muted;
        }
    }

    function stepVolume(delta) {
        if (audioSink?.audio) {
            const next = Math.max(0.0, Math.min(1.5, audioSink.audio.volume + delta));
            audioSink.audio.volume = next;
            showOsd("volume");
        }
    }

    // ---- UPower Battery & Power Profiles ----
    readonly property var batteryDevice: UPower.displayDevice
    readonly property bool batteryAvailable: batteryDevice?.isLaptopBattery ?? false
    readonly property int batteryPercent: Math.round(((batteryDevice?.percentage ?? 0) * 100))
    readonly property bool batteryCharging: batteryDevice?.state === UPowerDeviceState.Charging
        || batteryDevice?.state === UPowerDeviceState.FullyCharged

    function batteryIcon() {
        if (batteryCharging) return "";
        if (batteryPercent >= 85) return "";
        if (batteryPercent >= 60) return "";
        if (batteryPercent >= 35) return "";
        if (batteryPercent >= 15) return "";
        return "";
    }

    function powerProfileIcon() {
        switch (PowerProfiles.profile) {
        case PowerProfile.Performance: return "";
        case PowerProfile.PowerSaver: return "";
        default: return "";
        }
    }

    function powerProfileLabel() {
        switch (PowerProfiles.profile) {
        case PowerProfile.Performance: return "Performance";
        case PowerProfile.PowerSaver: return "Power Saver";
        default: return "Balanced";
        }
    }

    function setPowerProfile(profileEnum) {
        PowerProfiles.profile = profileEnum;
    }

    function cyclePowerProfile() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (PowerProfiles.profile === PowerProfile.Balanced) {
            if (PowerProfiles.hasPerformanceProfile) {
                PowerProfiles.profile = PowerProfile.Performance;
            } else {
                PowerProfiles.profile = PowerProfile.PowerSaver;
            }
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }

    // ---- Brightness ----
    property Process _brightnessQuery: Process {
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.trim().split(",");
                if (parts.length >= 4) {
                    const pct = parseInt(parts[3].replace("%", ""), 10);
                    if (!isNaN(pct)) {
                        root.brightnessPercent = pct;
                    }
                }
            }
        }
    }

    property Process _brightnessSetter: Process {
        onExited: root.refreshBrightness()
    }

    function refreshBrightness() {
        if (!_brightnessQuery.running) {
            _brightnessQuery.running = true;
        }
    }

    function stepBrightness(deltaStr) {
        _brightnessSetter.command = ["brightnessctl", "set", deltaStr];
        _brightnessSetter.running = true;
        showOsd("brightness");
    }

    // ---- OSD ----
    property Timer _osdTimer: Timer {
        interval: 1600
        repeat: false
        onTriggered: root.osdVisible = false
    }

    function showOsd(kind) {
        osdKind = kind;
        if (kind === "brightness") {
            refreshBrightness();
        }
        osdVisible = true;
        _osdTimer.restart();
    }

    // ---- Notification Server ----
    property NotificationServer notificationServer: NotificationServer {
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true;
            if (!root.doNotDisturb && !root.notificationsOpen) {
                root.toastIds = [notification.id].concat(root.toastIds).slice(0, 4);
            }
        }
    }

    function dismissToast(id) {
        toastIds = toastIds.filter((item) => item !== id);
    }

    function clearAllNotifications() {
        const list = notificationServer.trackedNotifications.values;
        for (let i = list.length - 1; i >= 0; i--) {
            list[i].dismiss();
        }
        toastIds = [];
    }

    function runDetached(cmdList) {
        Quickshell.execDetached(cmdList);
    }

    // ---- Night Light (hyprsunset) ----
    function applyNightLight() {
        if (settings.nightLightEnabled) {
            Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(settings.nightLightTemp || 4500)]);
        } else {
            Quickshell.execDetached(["hyprctl", "hyprsunset", "identity"]);
        }
    }

    function toggleNightLight() {
        setSetting("nightLightEnabled", !settings.nightLightEnabled, false);
    }

    // ---- Wallpaper (swww) ----
    function setWallpaper(path) {
        setSetting("wallpaperPath", path || "", false);
        if (path && path.length > 0) {
            Quickshell.execDetached(["swww", "img", path, "--transition-type", "fade", "--transition-duration", "0.6"]);
        } else {
            Quickshell.execDetached(["swww", "clear", Theme.stripHash(Theme.base)]);
        }
    }

    // ---- Screen Recording (wf-recorder) ----
    property Process _recProc: Process {
        onExited: root.recordingActive = false
    }

    function toggleRecording() {
        if (recordingActive) {
            Quickshell.execDetached(["pkill", "-INT", "wf-recorder"]);
            recordingActive = false;
            Quickshell.execDetached(["notify-send", "Screen Recording", "Saved to ~/Videos/Recordings"]);
        } else {
            const cmd = "mkdir -p \"$HOME/Videos/Recordings\" && exec wf-recorder -f \"$HOME/Videos/Recordings/rec-$(date +%Y%m%d-%H%M%S).mp4\"";
            _recProc.command = ["sh", "-c", cmd];
            _recProc.running = true;
            recordingActive = true;
            Quickshell.execDetached(["notify-send", "Screen Recording", "Recording started (Super+Shift+R to stop)"]);
        }
    }

    // ---- Battery Charge Threshold (80% / 100%) ----
    property Process _batCapProbe: Process {
        command: ["sh", "-c", "p=$(ls /sys/class/power_supply/BAT*/charge_control_end_threshold 2>/dev/null | head -n1); [ -n \"$p\" ] && printf '%s|%s\\n' \"$p\" \"$(cat \"$p\" 2>/dev/null)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = this.text.trim();
                if (!out) return;
                const parts = out.split("|");
                root.batteryThresholdPath = parts[0] || "";
                const v = parseInt(parts[1] || "100", 10);
                if (!isNaN(v)) root.batteryThresholdValue = v;
            }
        }
    }

    property Process _batCapSetter: Process {
        onExited: root._batCapProbe.running = true
    }

    function setBatteryThreshold(limit) {
        if (!batteryThresholdPath) return;
        _batCapSetter.command = [
            "pkexec", "sh", "-c",
            "printf '%s\\n' \"$1\" > \"$2\"",
            "_", String(limit), batteryThresholdPath
        ];
        _batCapSetter.running = true;
    }

    // ---- Background Health Agent State (~/.local/state/arch-agent/alerts.json) ----
    property var agentAlerts: []
    property string agentLastScan: "Never"
    property string agentBackend: "Built-in Diagnostics"
    property bool agentBusy: false

    // Antigravity CLI Usage & Active Sessions
    property bool agyAvailable: false
    property string agySummary: ""
    property var agyGroups: []
    property var agySessions: []
    property int agyActiveCount: 0
    property bool agyBusy: false

    property Process _agyProc: Process {
        command: [root.homeDir + "/.local/bin/arch-health-agent", "--agy-status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    root.agyAvailable = !!data.available;
                    root.agySummary = data.summary || "";
                    root.agyGroups = Array.isArray(data.groups) ? data.groups : [];
                    root.agySessions = Array.isArray(data.sessions) ? data.sessions : [];
                    root.agyActiveCount = Number(data.activeCount || 0);
                } catch (e) {
                    root.agyAvailable = false;
                }
                root.agyBusy = false;
            }
        }
        onExited: root.agyBusy = false
    }

    function refreshAgyStatus() {
        if (agyBusy) return;
        agyBusy = true;
        _agyProc.running = true;
    }

    property FileView _agentAlertsFile: FileView {
        path: root.homeDir + "/.local/state/arch-agent/alerts.json"
        watchChanges: true
        onLoaded: root.parseAgentAlerts(this.text())
        onFileChanged: this.reload()
    }

    property Process _agentProc: Process {
        onExited: {
            root.agentBusy = false;
            root._agentAlertsFile.reload();
        }
    }

    function parseAgentAlerts(raw) {
        try {
            if (!raw || !raw.trim()) {
                agentAlerts = [];
                return;
            }
            const parsed = JSON.parse(raw);
            agentAlerts = Array.isArray(parsed.alerts) ? parsed.alerts : [];
            agentLastScan = parsed.lastScan || "Unknown";
            agentBackend = parsed.agentBackend || "Built-in Diagnostics";
        } catch (e) {
            agentAlerts = [];
        }
    }

    function runAgentScan() {
        if (agentBusy) return;
        agentBusy = true;
        _agentProc.command = [homeDir + "/.local/bin/arch-health-agent", "--scan"];
        _agentProc.running = true;
    }

    function analyzeAgentAlert(alertId) {
        if (agentBusy) return;
        agentBusy = true;
        _agentProc.command = [homeDir + "/.local/bin/arch-health-agent", "--analyze", alertId];
        _agentProc.running = true;
    }

    function dismissAgentAlert(alertId) {
        if (agentBusy) return;
        agentBusy = true;
        _agentProc.command = [homeDir + "/.local/bin/arch-health-agent", "--dismiss", alertId];
        _agentProc.running = true;
    }

    property SystemClock clock: SystemClock {
        precision: SystemClock.Minutes
    }

    Component.onCompleted: {
        loadSettingsFromFile();
        refreshInstalledFonts();
        refreshBrightness();
        _batCapProbe.running = true;
        refreshAgyStatus();
    }
}
