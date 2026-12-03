-- Hyprland Lua Configuration (Hyprland 0.55+ + Quickshell)
-- Tailored for AMD Ryzen 7 7735HS + Radeon 680M Laptop
-- Customizations are loaded from ~/.config/hypr/user-overrides.lua (managed by the Settings window).

local home = os.getenv("HOME") or ""
local ok, cfg = pcall(dofile, home .. "/.config/hypr/user-overrides.lua")
if not ok or type(cfg) ~= "table" then
    cfg = {}
end

local function opt(key, fallback)
    if cfg[key] ~= nil then return cfg[key] end
    return fallback
end

local mainMod      = opt("mainMod", "SUPER")
local terminal     = opt("terminal", "alacritty")
local fileManager  = opt("fileManager", "nautilus")
local browser      = opt("browser", "brave")
local accentHex    = opt("accentHex", "7daea3")
local secondHex    = opt("secondaryHex", "d3869b")
local baseHex      = opt("baseHex", "282828")
local inactiveHex  = opt("inactiveBorderHex", "45403d")

-- Monitors (auto-detect native laptop display & external monitors)
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = opt("monitorScale", "1"),
})

-- Environment Variables
local currentPath = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
if home ~= "" and not string.find(":" .. currentPath .. ":", ":" .. home .. "/.local/bin:", 1, true) then
    hl.env("PATH", home .. "/.local/bin:" .. currentPath)
end
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("TERMINAL", terminal)
hl.env("EDITOR", "nvim")
hl.env("BROWSER", browser)
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Core Configuration
hl.config({
    general = {
        gaps_in = opt("gapsIn", 6),
        gaps_out = opt("gapsOut", 10),
        border_size = opt("borderSize", 2),
        col = {
            active_border = {
                colors = { "rgba(" .. accentHex .. "ee)", "rgba(" .. secondHex .. "ee)" },
                angle = 45,
            },
            inactive_border = "rgba(" .. inactiveHex .. "aa)",
        },
        layout = opt("layout", "dwindle"),
    },
    decoration = {
        rounding = opt("rounding", 12),
        rounding_power = opt("roundingPower", 2.0),
        active_opacity = opt("activeOpacity", 1.0),
        inactive_opacity = opt("inactiveOpacity", 0.96),
        blur = {
            enabled = opt("blurEnabled", true),
            size = opt("blurSize", 6),
            passes = opt("blurPasses", 2),
        },
    },
    animations = {
        enabled = opt("animationsEnabled", true),
    },
    dwindle = {
        preserve_split = true,
    },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        background_color = "rgb(" .. baseHex .. ")",
    },
    input = {
        kb_layout = opt("kbLayout", "us"),
        follow_mouse = opt("followMouse", 1),
        sensitivity = opt("sensitivity", 0.0),
        touchpad = {
            natural_scroll = opt("naturalScroll", true),
            tap_to_click = opt("tapToClick", true),
            disable_while_typing = opt("disableWhileTyping", true),
        },
    },
})

-- Laptop 3-finger trackpad workspace swipe
if opt("workspaceSwipe", true) then
    hl.gesture({
        fingers = 3,
        direction = "horizontal",
        action = "workspace",
    })
end

-- Autostart Unified Quickshell + Wallpaper + Night Light + Applets
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    hl.exec_cmd("quickshell")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("hyprsunset")
    hl.exec_cmd("$HOME/.config/hypr/autostart-wallpaper.sh")
    hl.exec_cmd("nm-applet --indicator")
    hl.exec_cmd("blueman-applet")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
end)

-- Window Rules: keep utility apps, file pickers, settings, and dialogs floating at proper sizes
local sizedPopups = {
    { class = "^org\\.pulseaudio\\.pavucontrol$", size = { 820, 540 } },
    { class = "^blueman-manager$",                size = { 720, 480 } },
    { class = "^nm-connection-editor$",           size = { 720, 500 } },
    { class = "^org\\.gnome\\.FileRoller$",       size = { 800, 520 } },
    { class = "^xdg-desktop-portal-gtk$",         size = { 920, 620 } },
    { class = "^qt[56]ct$",                       size = { 760, 540 } },
}

for _, rule in ipairs(sizedPopups) do
    hl.window_rule({
        match = { class = rule.class },
        float = true,
        center = true,
        size = rule.size,
    })
end

hl.window_rule({
    match = { title = "^Hyprland Settings$" },
    float = true,
    center = true,
    size = { 900, 640 },
})

hl.window_rule({
    match = { title = "^Software Installer$" },
    float = true,
    center = true,
    size = { 900, 640 },
})

hl.window_rule({
    match = { title = "^Software Task$" },
    float = true,
    center = true,
    size = { 760, 440 },
})

hl.window_rule({
    match = { title = "^Keybind Explorer$" },
    float = true,
    center = true,
    size = { 880, 620 },
})

hl.window_rule({
    match = { title = "^Agent Diagnostics$" },
    float = true,
    center = true,
    size = { 900, 640 },
})

for _, app_class in ipairs({
    ".*polkit.*",
    "^com\\.gabm\\.satty$",
}) do
    hl.window_rule({
        match = { class = app_class },
        float = true,
        center = true,
    })
end

hl.window_rule({
    match = {
        class = "^vlc$",
        title = "^(Preferences|Open .*|Media Information|Codec Information)$",
    },
    float = true,
    center = true,
})

hl.window_rule({
    match = {
        title = "^(Open File|Open Folder|Save File|Save As|Select File|Choose Files|File Operation Progress|Confirm|Properties|Rename.*|Authentication Required)$",
    },
    float = true,
    center = true,
})

-- Configurable Keybinds (from user-overrides.lua, falling back to defaults)
local function formatCombo(modStr, keyStr)
    if modStr and modStr ~= "" then
        return modStr:gsub("%s+", " + ") .. " + " .. keyStr
    end
    return keyStr
end

local function bindAction(combo, action, value)
    if action == "exec" then
        hl.bind(combo, hl.dsp.exec_cmd(value))
    elseif action == "close" then
        hl.bind(combo, hl.dsp.window.close())
    elseif action == "fullscreen" then
        hl.bind(combo, hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
    elseif action == "float" then
        hl.bind(combo, hl.dsp.window.float({ action = "toggle" }))
    elseif action == "pseudo" then
        hl.bind(combo, hl.dsp.window.pseudo())
    elseif action == "exit" then
        hl.bind(combo, hl.dsp.exit())
    end
end

local defaultBinds = {
    { mod = mainMod,              key = "Return", action = "exec",       value = terminal },
    { mod = mainMod,              key = "Space",  action = "exec",       value = "qs ipc call shell toggleLauncher" },
    { mod = mainMod,              key = "V",      action = "exec",       value = "qs ipc call shell toggleClipboard" },
    { mod = mainMod,              key = "N",      action = "exec",       value = "qs ipc call shell toggleNotifications" },
    { mod = mainMod,              key = "C",      action = "exec",       value = "qs ipc call shell toggleControlCenter" },
    { mod = mainMod .. " SHIFT",  key = "slash",  action = "exec",       value = "qs ipc call shell toggleCheatsheet" },
    { mod = mainMod,              key = "A",      action = "exec",       value = "qs ipc call shell toggleAgent" },
    { mod = mainMod .. " SHIFT",  key = "C",      action = "exec",       value = "sh -c 'c=$(hyprpicker -a) && [ -n \"$c\" ] && notify-send \"Color Copied\" \"$c\"'" },
    { mod = mainMod .. " SHIFT",  key = "R",      action = "exec",       value = "qs ipc call shell toggleRecording" },
    { mod = mainMod,              key = "comma",  action = "exec",       value = "qs ipc call shell toggleSettings" },
    { mod = mainMod,              key = "I",      action = "exec",       value = "qs ipc call shell toggleSoftware" },
    { mod = mainMod,              key = "Escape", action = "exec",       value = "qs ipc call shell togglePowerMenu" },
    { mod = mainMod,              key = "E",      action = "exec",       value = fileManager },
    { mod = mainMod,              key = "B",      action = "exec",       value = browser },
    { mod = mainMod,              key = "L",      action = "exec",       value = "hyprlock" },
    { mod = mainMod,              key = "Q",      action = "close",      value = "" },
    { mod = mainMod,              key = "F",      action = "fullscreen", value = "" },
    { mod = mainMod,              key = "T",      action = "float",      value = "" },
    { mod = mainMod,              key = "P",      action = "pseudo",     value = "" },
    { mod = mainMod .. " SHIFT",  key = "M",      action = "exit",       value = "" },
}

local bindList = type(cfg.keybinds) == "table" and cfg.keybinds or defaultBinds
for _, b in ipairs(bindList) do
    if b.key and b.key ~= "" and b.action then
        bindAction(formatCombo(b.mod or "", b.key), b.action, b.value or "")
    end
end

-- Screenshots (region and fullscreen -> annotated in Satty)
hl.bind("Print", hl.dsp.exec_cmd('grim -g "$(slurp)" - | satty --filename - --output-filename ~/Pictures/Screenshots/screenshot-$(date +%Y%m%d-%H%M%S).png'))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd('grim - | satty --filename - --output-filename ~/Pictures/Screenshots/screenshot-$(date +%Y%m%d-%H%M%S).png'))

-- Focus Navigation (Arrow keys)
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }))

-- Workspaces 1..9
for i = 1, 9 do
    hl.bind(mainMod .. " + " .. i, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end

-- Mouse Drag & Resize
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Laptop Hardware Keys (Audio, Mic, Brightness, Media + Quickshell OSD)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+ && qs ipc call osd showVolume"), { repeating = true, locked = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && qs ipc call osd showVolume"), { repeating = true, locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && qs ipc call osd showVolume"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set +5% && qs ipc call osd showBrightness"), { repeating = true, locked = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%- && qs ipc call osd showBrightness"), { repeating = true, locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("qs ipc call shell togglePowerMenu"))
