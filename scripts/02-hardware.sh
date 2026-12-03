#!/usr/bin/env bash
# Stage 2 - Module 02: AMD Radeon 680M graphics, PipeWire audio, power management, Bluetooth & printing.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

setup_graphics() {
    log_info "Installing Mesa / Vulkan / VA-API graphics stack for AMD Radeon 680M..."
    install_pacman_pkgs \
        mesa \
        lib32-mesa \
        vulkan-radeon \
        lib32-vulkan-radeon \
        libva-utils
}

setup_audio() {
    log_info "Installing PipeWire audio stack..."
    install_pacman_pkgs \
        pipewire \
        pipewire-alsa \
        pipewire-pulse \
        pipewire-jack \
        wireplumber \
        pavucontrol \
        playerctl

    sudo systemctl --global enable \
        pipewire.socket \
        pipewire-pulse.socket \
        wireplumber.service
}

setup_laptop_and_connectivity() {
    log_info "Installing laptop power, brightness, Bluetooth, and printer packages..."
    install_pacman_pkgs \
        power-profiles-daemon \
        acpi \
        upower \
        brightnessctl \
        bluez \
        bluez-utils \
        blueman \
        network-manager-applet \
        cups \
        system-config-printer

    enable_now_system_services \
        power-profiles-daemon.service \
        bluetooth.service \
        cups.service

    log_info "Configuring laptop lid and power-button policy (logind)..."
    sudo mkdir -p /etc/systemd/logind.conf.d
    cat <<'EOF' | sudo tee /etc/systemd/logind.conf.d/10-laptop.conf >/dev/null
[Login]
HandlePowerKey=ignore
HandleLidSwitch=suspend
HandleLidSwitchDocked=ignore
EOF
}

setup_graphics
setup_audio
setup_laptop_and_connectivity
