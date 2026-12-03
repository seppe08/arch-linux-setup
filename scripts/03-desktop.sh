#!/usr/bin/env bash
# Stage 2 - Module 03: Hyprland compositor, SDDM login manager, Quickshell, apps, fonts & themes.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

setup_login_manager() {
    log_info "Installing and configuring SDDM (arkyon theme + Wayland Hyprland greeter)..."
    install_pacman_pkgs sddm qt6-multimedia uwsm

    sudo mkdir -p /etc/sddm.conf.d /var/lib/sddm /usr/share/sddm/themes/arkyon /usr/share/wayland-sessions
    sudo cp -a "${REPO_DIR}/dotfiles/arkyon-default/sddm/arkyon/." /usr/share/sddm/themes/arkyon/
    sudo cp -f "${REPO_DIR}/dotfiles/arkyon-default/sddm/hyprland.lua" /usr/share/sddm/hyprland.lua
    sudo cp -a "${REPO_DIR}/dotfiles/arkyon-default/wayland-sessions/." /usr/share/wayland-sessions/

    cat <<'EOF' | sudo tee /etc/sddm.conf.d/10-wayland.conf >/dev/null
[General]
DisplayServer=wayland

[Wayland]
CompositorCommand=start-hyprland -- --config /usr/share/sddm/hyprland.lua
EOF

    cat <<'EOF' | sudo tee /etc/sddm.conf.d/99-arkyon-login.conf >/dev/null
[Theme]
Current=arkyon

[Users]
RememberLastUser=true
RememberLastSession=true
EOF

    if [[ "${ENABLE_AUTOLOGIN:-true}" == "true" ]]; then
        cat <<EOF | sudo tee /etc/sddm.conf.d/autologin.conf >/dev/null
[Autologin]
User=${USER}
Session=arkyon.desktop
EOF
    else
        sudo rm -f /etc/sddm.conf.d/autologin.conf
    fi

    cat <<EOF | sudo tee /var/lib/sddm/state.conf >/dev/null
[Last]
Session=arkyon.desktop
User=${USER}
EOF
    sudo chown -R sddm:sddm /var/lib/sddm 2>/dev/null || true

    sudo systemctl disable greetd.service 2>/dev/null || true
    enable_system_services sddm.service
}

setup_hyprland_stack() {
    log_info "Installing Hyprland, Quickshell, Qt6 QML modules, and Wayland essentials..."
    install_pacman_pkgs \
        hyprland \
        hyprpolkitagent \
        hyprland-guiutils \
        xdg-desktop-portal-hyprland \
        xdg-desktop-portal-gtk \
        quickshell \
        qt6-base \
        qt6-declarative \
        qt6-multimedia \
        qt6-svg \
        qt6-imageformats \
        qt6-wayland \
        hyprlock \
        hypridle \
        hyprsunset \
        hyprpicker \
        libnotify \
        wl-clipboard \
        cliphist \
        grim \
        slurp \
        ffmpeg \
        imagemagick \
        tesseract \
        tesseract-data-eng \
        zbar \
        jq \
        socat \
        udiskie
}

setup_user_apps() {
    log_info "Installing user applications, CLI utilities, fonts, and themes..."
    install_pacman_pkgs \
        alacritty \
        foot \
        chromium \
        xdg-terminal-exec \
        xdg-user-dirs \
        nautilus \
        evince \
        imv \
        mpv \
        gvfs \
        gvfs-mtp \
        gvfs-smb \
        file-roller \
        neovim \
        ripgrep \
        fd \
        fzf \
        lazygit \
        tmux \
        fastfetch \
        gum \
        bash-completion \
        starship \
        btop \
        eza \
        bat \
        unzip \
        p7zip \
        man-db \
        man-pages \
        noto-fonts \
        noto-fonts-cjk \
        noto-fonts-emoji \
        ttf-jetbrains-mono-nerd \
        otf-geist-mono-nerd \
        ttf-nerd-fonts-symbols \
        ttf-nerd-fonts-symbols-mono \
        woff2-font-awesome \
        adw-gtk-theme \
        gnome-themes-extra \
        papirus-icon-theme \
        qt5ct \
        qt6ct

    xdg-user-dirs-update || true
}

setup_login_manager
setup_hyprland_stack
setup_user_apps
