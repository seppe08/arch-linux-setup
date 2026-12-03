require("default.hypr.startup-cursor")

hl.on("hyprland.start", function()
  if arkyon_startup_cursor_pending then
    hl.env("XCURSOR_PATH", arkyon_startup_cursor.path)
    hl.env("XCURSOR_THEME", arkyon_startup_cursor.xcursor)
  end

  hl.exec_cmd("dbus-update-activation-environment --systemd --all")

  hl.exec_cmd("arkyon-launch-shell")
  hl.exec_cmd("arkyon-provision-first-run")
  hl.exec_cmd("arkyon-powerprofiles-init")
  hl.exec_cmd(o.launch("arkyon-hyprland-monitor-watch"))
  hl.exec_cmd(o.launch("udiskie --automount --no-notify --no-tray"))

  hl.exec_cmd("sleep 2 && arkyon-hook post-boot")
end)
