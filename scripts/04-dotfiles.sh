#!/usr/bin/env bash
# Stage 2 - Module 04: Deploy Hyprland, Quickshell, Alacritty, Bash, and theming dotfiles.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"

DOTFILES_DIR="${REPO_DIR}/dotfiles"

deploy_user_dotfiles() {
    log_info "Deploying configuration files to ${HOME}..."

    local -A file_map=(
        ["${DOTFILES_DIR}/hypr/hyprland.lua"]="${HOME}/.config/hypr/hyprland.lua"
        ["${DOTFILES_DIR}/hypr/hyprlock.conf"]="${HOME}/.config/hypr/hyprlock.conf"
        ["${DOTFILES_DIR}/hypr/hypridle.conf"]="${HOME}/.config/hypr/hypridle.conf"
        ["${DOTFILES_DIR}/quickshell/shell.qml"]="${HOME}/.config/quickshell/shell.qml"
        ["${DOTFILES_DIR}/quickshell/singletons/qmldir"]="${HOME}/.config/quickshell/singletons/qmldir"
        ["${DOTFILES_DIR}/quickshell/singletons/Theme.qml"]="${HOME}/.config/quickshell/singletons/Theme.qml"
        ["${DOTFILES_DIR}/quickshell/singletons/Services.qml"]="${HOME}/.config/quickshell/singletons/Services.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Bar.qml"]="${HOME}/.config/quickshell/modules/Bar.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Launcher.qml"]="${HOME}/.config/quickshell/modules/Launcher.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Notifications.qml"]="${HOME}/.config/quickshell/modules/Notifications.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Osd.qml"]="${HOME}/.config/quickshell/modules/Osd.qml"
        ["${DOTFILES_DIR}/quickshell/modules/PowerMenu.qml"]="${HOME}/.config/quickshell/modules/PowerMenu.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Settings.qml"]="${HOME}/.config/quickshell/modules/Settings.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Software.qml"]="${HOME}/.config/quickshell/modules/Software.qml"
        ["${DOTFILES_DIR}/quickshell/modules/ControlCenter.qml"]="${HOME}/.config/quickshell/modules/ControlCenter.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Cheatsheet.qml"]="${HOME}/.config/quickshell/modules/Cheatsheet.qml"
        ["${DOTFILES_DIR}/quickshell/modules/Agent.qml"]="${HOME}/.config/quickshell/modules/Agent.qml"
        ["${DOTFILES_DIR}/systemd/arch-health-agent.service"]="${HOME}/.config/systemd/user/arch-health-agent.service"
        ["${DOTFILES_DIR}/systemd/arch-health-agent.timer"]="${HOME}/.config/systemd/user/arch-health-agent.timer"
        ["${DOTFILES_DIR}/brave/brave-flags.conf"]="${HOME}/.config/brave-flags.conf"
        ["${DOTFILES_DIR}/environment.d/wayland.conf"]="${HOME}/.config/environment.d/wayland.conf"
        ["${DOTFILES_DIR}/xdg/mimeapps.list"]="${HOME}/.config/mimeapps.list"
        ["${DOTFILES_DIR}/xdg/xdg-terminals.list"]="${HOME}/.config/xdg-terminals.list"
        ["${DOTFILES_DIR}/nvim/init.lua"]="${HOME}/.config/nvim/init.lua"
        ["${DOTFILES_DIR}/bash/starship.toml"]="${HOME}/.config/starship.toml"
        ["${DOTFILES_DIR}/bash/.bashrc"]="${HOME}/.bashrc"
    )

    local src
    for src in "${!file_map[@]}"; do
        deploy_config_file "${src}" "${file_map[${src}]}" 0644
    done

    # Deploy initial GUI-managed files only if missing so Settings changes are preserved
    local -A default_only_map=(
        ["${DOTFILES_DIR}/hypr/settings.json"]="${HOME}/.config/hypr/settings.json"
        ["${DOTFILES_DIR}/hypr/user-overrides.lua"]="${HOME}/.config/hypr/user-overrides.lua"
        ["${DOTFILES_DIR}/hypr/custom-cheatsheet.json"]="${HOME}/.config/hypr/custom-cheatsheet.json"
        ["${DOTFILES_DIR}/agent/config.env"]="${HOME}/.config/arch-agent/config.env"
        ["${DOTFILES_DIR}/fontconfig/fonts.conf"]="${HOME}/.config/fontconfig/fonts.conf"
        ["${DOTFILES_DIR}/alacritty/alacritty.toml"]="${HOME}/.config/alacritty/alacritty.toml"
        ["${DOTFILES_DIR}/gtk/settings.ini"]="${HOME}/.config/gtk-3.0/settings.ini"
        ["${DOTFILES_DIR}/qt/qtct.conf"]="${HOME}/.config/qt6ct/qt6ct.conf"
    )
    for src in "${!default_only_map[@]}"; do
        if [[ ! -f "${default_only_map[${src}]}" ]]; then
            deploy_config_file "${src}" "${default_only_map[${src}]}" 0644
        fi
    done

    if [[ ! -f "${HOME}/.config/gtk-4.0/settings.ini" ]]; then
        deploy_config_file "${DOTFILES_DIR}/gtk/settings.ini" "${HOME}/.config/gtk-4.0/settings.ini" 0644
    fi
    if [[ ! -f "${HOME}/.config/qt5ct/qt5ct.conf" ]]; then
        deploy_config_file "${DOTFILES_DIR}/qt/qtct.conf" "${HOME}/.config/qt5ct/qt5ct.conf" 0644
    fi
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f || true

    deploy_config_file "${DOTFILES_DIR}/hypr/autostart-wallpaper.sh" "${HOME}/.config/hypr/autostart-wallpaper.sh" 0755
    deploy_config_file "${DOTFILES_DIR}/agent/arch-health-agent.py" "${HOME}/.local/bin/arch-health-agent" 0755

    mkdir -p "${HOME}/Pictures/Screenshots" "${HOME}/Pictures/Wallpapers" "${HOME}/Videos/Recordings" "${HOME}/.local/state/arch-agent"

    # Enable periodic background failure-watcher timer for the user
    if systemctl --user daemon-reload >/dev/null 2>&1; then
        systemctl --user enable --now arch-health-agent.timer || true
    else
        mkdir -p "${HOME}/.config/systemd/user/timers.target.wants"
        ln -sf "${HOME}/.config/systemd/user/arch-health-agent.timer" \
            "${HOME}/.config/systemd/user/timers.target.wants/arch-health-agent.timer"
    fi
}

apply_gtk_theme() {
    log_info "Applying GTK dark theme and Papirus icons..."
    if command -v gsettings >/dev/null 2>&1; then
        if [[ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]] && command -v dbus-run-session >/dev/null 2>&1; then
            dbus-run-session -- bash -c '
                gsettings set org.gnome.desktop.interface color-scheme "prefer-dark"
                gsettings set org.gnome.desktop.interface gtk-theme "adw-gtk3-dark"
                gsettings set org.gnome.desktop.interface icon-theme "Papirus-Dark"
                gsettings set org.gnome.desktop.interface cursor-theme "Adwaita"
                gsettings set org.gnome.desktop.interface font-name "Inter Medium 10"
                gsettings set org.gnome.desktop.interface document-font-name "Source Serif 4 11"
                gsettings set org.gnome.desktop.interface monospace-font-name "GeistMono Nerd Font 11"
            ' || log_warn "Could not update GTK gsettings (will apply on desktop login)."
        else
            gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" || true
            gsettings set org.gnome.desktop.interface gtk-theme "adw-gtk3-dark" || true
            gsettings set org.gnome.desktop.interface icon-theme "Papirus-Dark" || true
            gsettings set org.gnome.desktop.interface cursor-theme "Adwaita" || true
            gsettings set org.gnome.desktop.interface font-name "Inter Medium 10" || true
            gsettings set org.gnome.desktop.interface document-font-name "Source Serif 4 11" || true
            gsettings set org.gnome.desktop.interface monospace-font-name "GeistMono Nerd Font 11" || true
        fi
    fi
}

deploy_user_dotfiles
apply_gtk_theme
log_ok "Dotfiles deployed successfully."
