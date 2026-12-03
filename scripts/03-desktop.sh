#!/usr/bin/env bash
# Stage 2 - Module 03: Hyprland compositor, login manager (greetd+tuigreet), Quickshell, apps, fonts & themes.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

setup_login_manager() {
    log_info "Installing and configuring greetd + tuigreet..."
    install_pacman_pkgs greetd greetd-tuigreet

    sudo mkdir -p /etc/greetd
    cat <<'EOF' | sudo tee /etc/greetd/config.toml >/dev/null
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --remember-session --asterisks --cmd start-hyprland"
user = "greeter"
EOF

    enable_system_services greetd.service
}

setup_hyprland_stack() {
    log_info "Installing Hyprland, Quickshell, Qt6 QML modules, and Wayland essentials..."
    install_pacman_pkgs \
        hyprland \
        hyprpolkitagent \
        hyprland-qt-support \
        xdg-desktop-portal-hyprland \
        xdg-desktop-portal-gtk \
        quickshell \
        qt6-base \
        qt6-declarative \
        qt6-svg \
        qt6-imageformats \
        qt5-wayland \
        qt6-wayland \
        hyprlock \
        hypridle \
        hyprsunset \
        hyprpicker \
        wf-recorder \
        swww \
        libnotify \
        wl-clipboard \
        cliphist \
        grim \
        slurp \
        satty
}

setup_user_apps() {
    log_info "Installing user applications, CLI utilities, fonts, and themes..."
    install_pacman_pkgs \
        alacritty \
        xdg-terminal-exec \
        xdg-user-dirs \
        nautilus \
        loupe \
        gvfs \
        gvfs-mtp \
        file-roller \
        neovim \
        ripgrep \
        fd \
        vlc \
        vlc-plugins-base \
        vlc-plugins-extra \
        vlc-gui-qt \
        bash-completion \
        starship \
        btop \
        eza \
        bat \
        unzip \
        p7zip \
        unrar \
        man-db \
        man-pages \
        noto-fonts \
        noto-fonts-cjk \
        noto-fonts-emoji \
        inter-font \
        adobe-source-serif-fonts \
        otf-geist-mono-nerd \
        ttf-nerd-fonts-symbols \
        ttf-nerd-fonts-symbols-mono \
        adw-gtk-theme \
        papirus-icon-theme \
        qt5ct \
        qt6ct

    if [[ "${INSTALL_AUR:-true}" == "true" ]]; then
        install_aur_pkgs brave-bin
    else
        log_warn "INSTALL_AUR is not 'true'; skipping Brave Browser (brave-bin)."
    fi

    log_info "Installing Antigravity CLI (agy)..."
    if command -v agy >/dev/null 2>&1 || [[ -x "${HOME}/.local/bin/agy" ]]; then
        log_ok "Antigravity CLI (agy) is already installed."
    else
        if curl -fsSL https://antigravity.google/cli/install.sh | bash; then
            log_ok "Antigravity CLI (agy) installed."
        else
            log_warn "Antigravity CLI installation failed; install later via: curl -fsSL https://antigravity.google/cli/install.sh | bash"
        fi
    fi

    xdg-user-dirs-update || true
    xdg-settings set default-web-browser brave-browser.desktop 2>/dev/null || true
}

setup_login_manager
setup_hyprland_stack
setup_user_apps
