#!/usr/bin/env bash
# Stage 2 - Module 02: Universal GPU (AMD/Intel/NVIDIA/VM), PipeWire audio, power, Bluetooth & printing.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

setup_graphics() {
    local gpu_info
    gpu_info="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' || true)"

    local -a gfx_pkgs=(mesa lib32-mesa libva-utils)

    if echo "${gpu_info}" | grep -qi 'amd\|ati\|radeon'; then
        log_info "Detected AMD GPU; adding vulkan-radeon + lib32-vulkan-radeon..."
        gfx_pkgs+=(vulkan-radeon lib32-vulkan-radeon)
    fi

    if echo "${gpu_info}" | grep -qi 'intel'; then
        log_info "Detected Intel GPU; adding vulkan-intel + intel-media-driver..."
        gfx_pkgs+=(vulkan-intel lib32-vulkan-intel intel-media-driver)
    fi

    if echo "${gpu_info}" | grep -qi 'nvidia'; then
        log_info "Detected NVIDIA GPU; adding nvidia-open + nvidia-utils..."
        gfx_pkgs+=(nvidia-open nvidia-utils lib32-nvidia-utils)
    fi

    install_pacman_pkgs "${gfx_pkgs[@]}"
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
    log_info "Installing power, brightness, Bluetooth, and printer packages..."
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
