pragma Singleton
import QtQuick

QtObject {
    id: theme

    property string presetId: "gruvbox-material"
    property string accentName: "blue"

    readonly property var presets: ({
        "gruvbox-material": {
            label: "Gruvbox Material (Dark Medium)",
            base: "#282828", mantle: "#1b1b1b", crust: "#141414",
            surface0: "#32302f", surface1: "#45403d", surface2: "#5a524c",
            text: "#d4be98", subtext: "#a89984",
            blue: "#7daea3", lavender: "#89b482", mauve: "#d3869b",
            green: "#a9b665", yellow: "#d8a657", red: "#ea6962",
            peach: "#e78a4e", teal: "#89b482"
        },
        "tokyo-night": {
            label: "Tokyo Night",
            base: "#1a1b26", mantle: "#16161e", crust: "#101014",
            surface0: "#24283b", surface1: "#3b4261", surface2: "#545c7e",
            text: "#c0caf5", subtext: "#9aa5ce",
            blue: "#7aa2f7", lavender: "#b4f9f8", mauve: "#bb9af7",
            green: "#9ece6a", yellow: "#e0af68", red: "#f7768e",
            peach: "#ff9e64", teal: "#73daca"
        },
        "nord": {
            label: "Nord",
            base: "#2e3440", mantle: "#272c36", crust: "#20242c",
            surface0: "#3b4252", surface1: "#434c5e", surface2: "#4c566a",
            text: "#eceff4", subtext: "#d8dee9",
            blue: "#88c0d0", lavender: "#81a1c1", mauve: "#b48ead",
            green: "#a3be8c", yellow: "#ebcb8b", red: "#bf616a",
            peach: "#d08770", teal: "#8fbcbb"
        },
        "gruvbox-dark": {
            label: "Gruvbox Dark",
            base: "#282828", mantle: "#1d2021", crust: "#141617",
            surface0: "#3c3836", surface1: "#504945", surface2: "#665c54",
            text: "#ebdbb2", subtext: "#bdae93",
            blue: "#83a598", lavender: "#8ec07c", mauve: "#d3869b",
            green: "#b8bb26", yellow: "#fabd2f", red: "#fb4934",
            peach: "#fe8019", teal: "#8ec07c"
        },
        "rose-pine": {
            label: "Rosé Pine",
            base: "#191724", mantle: "#1f1d2e", crust: "#12101a",
            surface0: "#26233a", surface1: "#403d52", surface2: "#524f67",
            text: "#e0def4", subtext: "#908caa",
            blue: "#31748f", lavender: "#c4a7e7", mauve: "#c4a7e7",
            green: "#9ccfd8", yellow: "#f6c177", red: "#eb6f92",
            peach: "#ea9a97", teal: "#9ccfd8"
        },
        "catppuccin-mocha": {
            label: "Catppuccin Mocha",
            base: "#1e1e2e", mantle: "#181825", crust: "#11111b",
            surface0: "#313244", surface1: "#45475a", surface2: "#585b70",
            text: "#cdd6f4", subtext: "#a6adc8",
            blue: "#89b4fa", lavender: "#b4befe", mauve: "#cba6f7",
            green: "#a6e3a1", yellow: "#f9e2af", red: "#f38ba8",
            peach: "#fab387", teal: "#94e2d5"
        }
    })

    readonly property var currentPreset: presets[presetId] ?? presets["gruvbox-material"]

    readonly property color base: currentPreset.base
    readonly property color mantle: currentPreset.mantle
    readonly property color crust: currentPreset.crust
    readonly property color surface0: currentPreset.surface0
    readonly property color surface1: currentPreset.surface1
    readonly property color surface2: currentPreset.surface2
    readonly property color text: currentPreset.text
    readonly property color subtext: currentPreset.subtext

    readonly property color lavender: currentPreset.lavender
    readonly property color mauve: currentPreset.mauve
    readonly property color green: currentPreset.green
    readonly property color yellow: currentPreset.yellow
    readonly property color red: currentPreset.red
    readonly property color peach: currentPreset.peach
    readonly property color teal: currentPreset.teal

    readonly property var accentPalette: ({
        "blue": currentPreset.blue,
        "mauve": currentPreset.mauve,
        "teal": currentPreset.teal,
        "green": currentPreset.green,
        "peach": currentPreset.peach,
        "red": currentPreset.red,
        "lavender": currentPreset.lavender
    })

    // Keep Theme.blue pointing to active accent so all modules reflect theme + accent live
    readonly property color accent: accentPalette[accentName] ?? currentPreset.blue
    readonly property color blue: accent

    // Translucent surface helpers derived dynamically from active palette
    readonly property color panelBg: Qt.rgba(base.r, base.g, base.b, 0.90)
    readonly property color overlayBg: Qt.rgba(mantle.r, mantle.g, mantle.b, 0.96)
    readonly property color borderSubtle: Qt.rgba(accent.r, accent.g, accent.b, 0.24)
    readonly property color borderStrong: Qt.rgba(accent.r, accent.g, accent.b, 0.60)

    function stripHash(c) {
        return String(c).replace("#", "");
    }

    // Typography & Metrics (Interface font falls back to Nerd Font for icons via fontconfig)
    property string interfaceFont: "Inter"
    property string interfaceFontWeight: "Medium"
    property string documentFont: "Source Serif 4"
    property string documentFontWeight: "Regular"
    property string monospaceFont: "GeistMono Nerd Font"
    property string monospaceFontWeight: "Regular"
    property string nerdFont: "GeistMono Nerd Font"
    property string nerdFontWeight: "Regular"

    function cssWeightFromStyle(styleStr) {
        const s = String(styleStr || "Regular").toLowerCase();
        if (s.indexOf("thin") !== -1 || s.indexOf("hairline") !== -1) return 100;
        if (s.indexOf("extralight") !== -1 || s.indexOf("ultralight") !== -1) return 200;
        if (s.indexOf("light") !== -1) return 300;
        if (s.indexOf("medium") !== -1) return 500;
        if (s.indexOf("semibold") !== -1 || s.indexOf("demibold") !== -1) return 600;
        if (s.indexOf("extrabold") !== -1 || s.indexOf("ultrabold") !== -1) return 800;
        if (s.indexOf("black") !== -1 || s.indexOf("heavy") !== -1) return 900;
        if (s.indexOf("bold") !== -1) return 700;
        return 400;
    }

    function qtWeightFromStyle(styleStr) {
        switch (cssWeightFromStyle(styleStr)) {
        case 100: return Font.Thin;
        case 200: return Font.ExtraLight;
        case 300: return Font.Light;
        case 500: return Font.Medium;
        case 600: return Font.DemiBold;
        case 700: return Font.Bold;
        case 800: return Font.ExtraBold;
        case 900: return Font.Black;
        default:  return Font.Normal;
        }
    }

    function isItalicStyle(styleStr) {
        const s = String(styleStr || "").toLowerCase();
        return s.indexOf("italic") !== -1 || s.indexOf("oblique") !== -1;
    }

    readonly property string fontFamily: interfaceFont
    readonly property int fontWeight: qtWeightFromStyle(interfaceFontWeight)
    readonly property bool fontItalic: isItalicStyle(interfaceFontWeight)
    readonly property int fontSizeSmall: 11
    readonly property int fontSizeNormal: 13
    readonly property int fontSizeLarge: 15
    readonly property int fontSizeTitle: 18

    readonly property int radiusSmall: 8
    readonly property int radiusMedium: 12
    readonly property int radiusLarge: 16
    readonly property int barHeight: 40
}
