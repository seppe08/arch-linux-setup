#!/usr/bin/env bash
# Stage 2 - Module 04: Deploy Arkyon system files (/usr/share/arkyon, /usr/local/bin)
# and user dotfiles (~/.config/hypr, ~/.config/arkyon, terminals, themes).

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

DOTFILES_DIR="${REPO_DIR}/dotfiles"

install_system_arkyon() {
    # When running Stage 2 standalone (not pre-baked ISO), stage /usr/share/arkyon and /usr/local/bin
    if [[ -f /usr/share/arkyon/shell/shell.qml && -x /usr/local/bin/arkyon ]]; then
        return 0
    fi

    log_info "Installing Arkyon runtime into /usr/share/arkyon and /usr/local/bin..."
    sudo mkdir -p /usr/share/arkyon /usr/local/bin /usr/share/plymouth/themes/arkyon
    sudo cp -a "${DOTFILES_DIR}/arkyon-shell" /usr/share/arkyon/shell
    sudo cp -a "${DOTFILES_DIR}/arkyon-default" /usr/share/arkyon/default
    sudo cp -a "${DOTFILES_DIR}/arkyon-applications" /usr/share/arkyon/applications
    sudo cp -a "${REPO_DIR}/themes" /usr/share/arkyon/themes
    sudo cp -a "${REPO_DIR}/assets/." /usr/share/arkyon/
    sudo cp -a "${DOTFILES_DIR}/arkyon-default/plymouth/." /usr/share/plymouth/themes/arkyon/
    sudo cp -a "${REPO_DIR}/bin/"* /usr/local/bin/
    sudo chmod 0755 /usr/local/bin/arkyon*
    sudo ln -sfn /usr/local/bin /usr/share/arkyon/bin
}

deploy_user_dotfiles() {
    log_info "Deploying Arkyon configuration files to ${HOME}..."

    mkdir -p \
        "${HOME}/.config/hypr" \
        "${HOME}/.config/arkyon" \
        "${HOME}/.config/fontconfig" \
        "${HOME}/.config/alacritty" \
        "${HOME}/.config/foot" \
        "${HOME}/.config/btop" \
        "${HOME}/.config/gtk-3.0" \
        "${HOME}/.config/gtk-4.0" \
        "${HOME}/.config/qt5ct" \
        "${HOME}/.config/qt6ct" \
        "${HOME}/.config/xdg-desktop-portal" \
        "${HOME}/.local/share/applications" \
        "${HOME}/.local/state/arkyon/current" \
        "${HOME}/.local/bin"

    # Preserve user overrides if present; stage initial Arkyon configs when missing
    local cfg_file
    for cfg_file in "${DOTFILES_DIR}/hypr/"*; do
        local base
        base="$(basename "${cfg_file}")"
        if [[ ! -f "${HOME}/.config/hypr/${base}" ]]; then
            cp -a "${cfg_file}" "${HOME}/.config/hypr/${base}"
        fi
    done

    cp -an "${DOTFILES_DIR}/arkyon-config/." "${HOME}/.config/arkyon/" 2>/dev/null || cp -a "${DOTFILES_DIR}/arkyon-config/." "${HOME}/.config/arkyon/"
    [[ -f "${HOME}/.config/arkyon/shell.json" ]] || cp -f "${DOTFILES_DIR}/arkyon-config/shell.json" "${HOME}/.config/arkyon/shell.json"

    for d in alacritty foot btop xdg-desktop-portal; do
        if [[ -d "${DOTFILES_DIR}/arkyon-default/${d}" ]]; then
            cp -an "${DOTFILES_DIR}/arkyon-default/${d}/." "${HOME}/.config/${d}/" 2>/dev/null || true
        fi
    done

    cp -f "${DOTFILES_DIR}/bash/.bashrc" "${HOME}/.bashrc"
    cp -f "${DOTFILES_DIR}/fontconfig/fonts.conf" "${HOME}/.config/fontconfig/fonts.conf"
    [[ -f "${HOME}/.config/starship.toml" ]] || cp -f "${DOTFILES_DIR}/bash/starship.toml" "${HOME}/.config/starship.toml"
    [[ -f "${HOME}/.config/gtk-3.0/settings.ini" ]] || cp -f "${DOTFILES_DIR}/gtk/settings.ini" "${HOME}/.config/gtk-3.0/settings.ini"
    [[ -f "${HOME}/.config/gtk-4.0/settings.ini" ]] || cp -f "${DOTFILES_DIR}/gtk/settings.ini" "${HOME}/.config/gtk-4.0/settings.ini"
    [[ -f "${HOME}/.config/qt6ct/qt6ct.conf" ]] || cp -f "${DOTFILES_DIR}/qt/qtct.conf" "${HOME}/.config/qt6ct/qt6ct.conf"
    [[ -f "${HOME}/.config/qt5ct/qt5ct.conf" ]] || cp -f "${DOTFILES_DIR}/qt/qtct.conf" "${HOME}/.config/qt5ct/qt5ct.conf"

    cp -an "${DOTFILES_DIR}/arkyon-applications/." "${HOME}/.local/share/applications/" 2>/dev/null || true
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f || true

    # Apply initial Arkyon theme (headless-safe inside chroot as well as live)
    local active_theme="${THEME_PRESET:-tokyo-night}"
    if command -v arkyon-theme-set >/dev/null 2>&1; then
        ARKYON_PATH="${ARKYON_PATH:-/usr/share/arkyon}" ARKYON_THEME_HEADLESS=1 \
            arkyon-theme-set "${active_theme}" >/dev/null 2>&1 || true
    fi

    mkdir -p "${HOME}/Pictures/Screenshots" "${HOME}/Pictures/Wallpapers" "${HOME}/Videos/Screencasts"
}

apply_gtk_theme() {
    # Skip live D-Bus/gsettings inside chroot/headless installs (avoids spawning gvfsd-fuse on ~/.gvfs);
    # gtk-3.0/4.0 settings.ini is already deployed and applies dark theme immediately on login.
    [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] || return 0
    log_info "Applying dark GTK + Papirus icons..."
    if command -v gsettings >/dev/null 2>&1; then
        GVFS_DISABLE_FUSE=1 dbus-run-session -- gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
        GVFS_DISABLE_FUSE=1 dbus-run-session -- gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' 2>/dev/null || true
        GVFS_DISABLE_FUSE=1 dbus-run-session -- gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
    fi
}

install_system_arkyon
deploy_user_dotfiles
apply_gtk_theme
