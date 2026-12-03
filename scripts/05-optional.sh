#!/usr/bin/env bash
# Stage 2 - Module 05: Docker (sudoless) and optional feature stacks controlled via config.env.

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

install_docker_sudoless() {
    [[ "${ENABLE_DOCKER:-true}" == "true" ]] || return 0
    log_info "Installing and configuring sudoless Docker (docker, compose, buildx)..."
    install_pacman_pkgs docker docker-compose docker-buildx

    sudo mkdir -p /etc/docker
    if [[ ! -f /etc/docker/daemon.json ]]; then
        cat <<'EOF' | sudo tee /etc/docker/daemon.json >/dev/null
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF
    fi

    sudo groupadd -f docker
    sudo usermod -aG docker "${USER}"
    enable_now_system_services docker.service
    log_ok "Sudoless Docker configured for '${USER}' (takes effect after next login/reboot)."
}

install_gaming_stack() {
    [[ "${ENABLE_GAMING:-false}" == "true" ]] || return 0
    log_info "Installing optional gaming stack (Radeon 680M + multilib)..."
    install_pacman_pkgs steam gamemode lib32-gamemode mangohud gamescope
}

install_dev_stack() {
    [[ "${ENABLE_DEV:-false}" == "true" ]] || return 0
    log_info "Installing optional developer CLI & container tools..."
    install_pacman_pkgs podman podman-compose lazygit tmux fzf
}

install_virt_stack() {
    [[ "${ENABLE_VIRTUALIZATION:-false}" == "true" ]] || return 0
    log_info "Installing optional QEMU/KVM virtualization stack..."
    install_pacman_pkgs qemu-desktop libvirt virt-manager dnsmasq edk2-ovmf
    enable_now_system_services libvirtd.service
    sudo usermod -aG libvirt "${USER}" || true
}

install_docker_sudoless
install_gaming_stack
install_dev_stack
install_virt_stack
