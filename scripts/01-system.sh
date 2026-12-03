#!/usr/bin/env bash
# Stage 2 - Module 01: System hygiene, firewall, Btrfs Snapper snapshots, and AUR helper (paru).

set -euo pipefail

REPO_DIR="${REPO_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"
load_config "${REPO_DIR}"

setup_system_services() {
    log_info "Updating system and installing maintenance/security packages..."
    sudo pacman -Syu --noconfirm
    install_pacman_pkgs pacman-contrib ufw reflector earlyoom python

    enable_now_system_services \
        NetworkManager.service \
        systemd-timesyncd.service \
        earlyoom.service \
        fstrim.timer \
        paccache.timer

    if [[ -n "${REFLECTOR_COUNTRIES:-}" ]]; then
        sudo mkdir -p /etc/xdg/reflector
        cat <<EOF | sudo tee /etc/xdg/reflector/reflector.conf >/dev/null
--save /etc/pacman.d/mirrorlist
--protocol https
--country ${REFLECTOR_COUNTRIES}
--latest 10
--sort rate
EOF
    fi
    enable_system_services reflector.timer
}

setup_firewall() {
    log_info "Configuring UFW firewall (deny incoming, allow outgoing)..."
    sudo ufw default deny incoming
    sudo ufw default allow outgoing
    sudo ufw --force enable
    enable_now_system_services ufw.service
}

setup_snapper() {
    log_info "Configuring Snapper Btrfs snapshots (${BOOTLOADER:-limine})..."
    install_pacman_pkgs snapper snap-pac inotify-tools

    if ! sudo snapper -c root list >/dev/null 2>&1; then
        log_info "Initializing Snapper 'root' configuration on /.snapshots..."
        if mountpoint -q /.snapshots; then
            sudo umount /.snapshots
        fi
        sudo rmdir /.snapshots 2>/dev/null || true
        sudo snapper -c root create-config /
        sudo btrfs subvolume delete /.snapshots
        sudo mkdir -p /.snapshots
        sudo mount -a
        sudo chmod 750 /.snapshots
    else
        log_ok "Snapper 'root' configuration already exists."
    fi

    local snapper_cfg="/etc/snapper/configs/root"
    if [[ -f "${snapper_cfg}" ]]; then
        sudo sed -i 's/^ALLOW_GROUPS=.*/ALLOW_GROUPS="wheel"/' "${snapper_cfg}"
        sudo sed -i 's/^SYNC_ACL=.*/SYNC_ACL="yes"/' "${snapper_cfg}"
        sudo sed -i "s/^NUMBER_LIMIT=.*/NUMBER_LIMIT=\"${SNAPPER_NUMBER_LIMIT:-10}\"/" "${snapper_cfg}"
        sudo sed -i "s/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY=\"${SNAPPER_TIMELINE_LIMIT_HOURLY:-4}\"/" "${snapper_cfg}"
        sudo sed -i "s/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY=\"${SNAPPER_TIMELINE_LIMIT_DAILY:-4}\"/" "${snapper_cfg}"
        sudo sed -i "s/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY=\"${SNAPPER_TIMELINE_LIMIT_WEEKLY:-2}\"/" "${snapper_cfg}"
        sudo sed -i "s/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY=\"${SNAPPER_TIMELINE_LIMIT_MONTHLY:-1}\"/" "${snapper_cfg}"
        sudo sed -i "s/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY=\"${SNAPPER_TIMELINE_LIMIT_YEARLY:-0}\"/" "${snapper_cfg}"
    fi

    enable_now_system_services \
        snapper-timeline.timer \
        snapper-cleanup.timer

    if [[ "${BOOTLOADER:-limine}" == "grub" ]]; then
        install_pacman_pkgs grub-btrfs
        enable_now_system_services grub-btrfsd.service
        log_info "Refreshing GRUB configuration..."
        sudo grub-mkconfig -o /boot/grub/grub.cfg
    fi

    if ! sudo snapper -c root list | grep -q 'factory-baseline'; then
        log_info "Creating initial 'factory-baseline' Btrfs snapshot..."
        sudo snapper -c root create -t single -d "factory-baseline" || true
    fi
}

setup_aur_helper() {
    if [[ "${INSTALL_AUR:-true}" != "true" ]]; then
        log_info "Skipping AUR helper installation (INSTALL_AUR=${INSTALL_AUR})."
        return 0
    fi

    if command -v paru >/dev/null 2>&1; then
        log_ok "paru is already installed."
        return 0
    fi

    log_info "Installing paru-bin from AUR..."
    local build_dir
    build_dir="$(mktemp -d /tmp/paru-bin.XXXXXX)"
    trap 'rm -rf "${build_dir}"' RETURN

    git clone --depth=1 https://aur.archlinux.org/paru-bin.git "${build_dir}/paru-bin"
    (
        cd "${build_dir}/paru-bin"
        makepkg -si --noconfirm
    )
    log_ok "paru installed successfully."
}

setup_system_services
setup_firewall
setup_aur_helper
setup_snapper
if [[ "${BOOTLOADER:-limine}" == "limine" && "${INSTALL_AUR:-true}" == "true" ]]; then
    if command -v paru >/dev/null 2>&1; then
        log_info "Installing optional Limine Snapper sync integration (limine-snapper-sync)..."
        paru -S --needed --noconfirm limine-snapper-sync || \
            log_warn "limine-snapper-sync unavailable; Snapper still manages snapshots under /.snapshots."
    fi
fi
