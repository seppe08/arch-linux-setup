-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
-- List current monitors and supported resolutions with: hyprctl monitors all

-- Monitor scale is Hyprland's scale for the output. It sizes everything
-- Wayland-native, accepts fractions (1.6, 1.75), and applies immediately.
-- "auto" lets Hyprland pick per display.
local arkyon_monitor_scale = "auto"
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = arkyon_monitor_scale })
-- Keep virtual QEMU/KVM displays locked at 1x scale so UI sizing never jumps in a VM.
hl.monitor({ output = "Virtual-1", mode = "preferred", position = "auto", scale = 1 })

-- Configure a specific monitor.
-- hl.monitor({ output = "DP-2", mode = "2560x1440@144", position = "0x0", scale = 1 })

-- Portrait/rotated secondary monitor (transform: 1 = 90°, 3 = 270°).
-- hl.monitor({ output = "DP-2", mode = "preferred", position = "auto", scale = 1, transform = 1 })

-- GDK scale is GDK_SCALE, the factor GTK draws its own UI at. It's what
-- sizes X11/XWayland windows, which Arkyon leaves unscaled so they stay
-- crisp instead of being stretched by the compositor. GTK only honors whole
-- numbers (set 2 only on true >=2x HiDPI displays).
local arkyon_gdk_scale = 1
hl.env("GDK_SCALE", tostring(arkyon_gdk_scale))
