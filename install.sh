#!/usr/bin/env bash
# Stage 1: Arch Linux Live ISO Base Installer
# Partitions disk (GPT + EFI + Btrfs subvolumes), installs base system,
# configures chroot environment, and stages Stage 2 for first boot.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/scripts/lib.sh"

LOG_FILE="${SCRIPT_DIR}/install-stage1.log"
exec > >(tee -a "${LOG_FILE}") 2>&1

preflight_checks() {
    log_section "Running preflight checks"
    [[ "${EUID}" -eq 0 ]] || die "install.sh must be run as root from the Arch Linux Live ISO."
    [[ -d /sys/firmware/efi/efivars ]] || die "System is not booted in UEFI mode. Enable UEFI (and disable CSM/Legacy boot)."

    if ! curl -fsI --max-time 5 https://archlinux.org >/dev/null 2>&1; then
        die "No internet connection detected. Connect via Ethernet or iwctl before running install.sh."
    fi

    log_ok "UEFI mode and internet connectivity verified."
    timedatectl set-ntp true || log_warn "Could not enable NTP time sync immediately."
}

prompt_missing_inputs() {
    log_section "Collecting installation parameters"

    if [[ -z "${USERNAME:-}" ]]; then
        while true; do
            read -rp "Enter your new Linux username (lowercase, e.g. seppe): " USERNAME
            if [[ "${USERNAME}" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
                break
            fi
            log_warn "Invalid username. Use lowercase letters, digits, '-' or '_' starting with a letter."
        done
    fi

    if [[ -z "${HOSTNAME:-}" ]]; then
        read -rp "Enter hostname [arch-laptop]: " HOSTNAME
        HOSTNAME="${HOSTNAME:-arch-laptop}"
    fi

    if [[ -z "${TIMEZONE:-}" ]]; then
        local detected_tz=""
        detected_tz="$(curl -fsSL --max-time 4 https://ipapi.co/timezone 2>/dev/null || true)"
        if [[ -n "${detected_tz}" && -f "/usr/share/zoneinfo/${detected_tz}" ]]; then
            read -rp "Detected timezone '${detected_tz}'. Press Enter to accept or type another (e.g. Asia/Kolkata): " tz_input
            TIMEZONE="${tz_input:-${detected_tz}}"
        else
            read -rp "Enter timezone (e.g. UTC, Europe/Brussels, Asia/Kolkata) [UTC]: " tz_input
            TIMEZONE="${tz_input:-UTC}"
        fi
    fi
    [[ -f "/usr/share/zoneinfo/${TIMEZONE}" ]] || die "Invalid timezone: ${TIMEZONE}"

    while true; do
        read -rsp "Enter password for user '${USERNAME}' (and root): " USER_PASSWORD
        echo
        read -rsp "Confirm password: " USER_PASSWORD_CONFIRM
        echo
        if [[ -z "${USER_PASSWORD}" ]]; then
            log_warn "Password cannot be empty."
        elif [[ "${USER_PASSWORD}" != "${USER_PASSWORD_CONFIRM}" ]]; then
            log_warn "Passwords do not match. Try again."
        else
            break
        fi
    done

    if [[ -z "${TARGET_DISK:-}" ]]; then
        echo
        log_info "Available block devices:"
        lsblk -dpno NAME,SIZE,MODEL,TRAN | grep -E '^/dev/(nvme|sd|vd|mmcblk)' || die "No suitable installation disks found."
        echo
        read -rp "Enter target disk path (e.g. /dev/nvme0n1 or /dev/vda): " TARGET_DISK
    fi

    [[ -b "${TARGET_DISK}" ]] || die "Target disk is not a valid block device: ${TARGET_DISK}"

    echo
    log_warn "DESTRUCTIVE ACTION: ALL DATA ON ${TARGET_DISK} WILL BE PERMANENTLY ERASED!"
    lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS "${TARGET_DISK}" || true
    echo
    local confirm=""
    read -rp "Type 'WIPE ${TARGET_DISK}' to confirm: " confirm
    [[ "${confirm}" == "WIPE ${TARGET_DISK}" ]] || die "Aborted by user."
}

prepare_live_pacman() {
    log_section "Preparing live ISO package manager and mirrors"
    configure_pacman_conf /etc/pacman.conf

    if [[ -n "${REFLECTOR_COUNTRIES:-}" ]] && command -v reflector >/dev/null 2>&1; then
        log_info "Updating mirrorlist with reflector (${REFLECTOR_COUNTRIES})..."
        reflector --country "${REFLECTOR_COUNTRIES}" --latest 10 --protocol https --sort rate --save /etc/pacman.d/mirrorlist || \
            log_warn "Reflector failed; continuing with existing mirrorlist."
    fi

    log_info "Refreshing package database and archlinux-keyring..."
    pacman -Sy --noconfirm archlinux-keyring
}

partition_and_mount() {
    log_section "Partitioning ${TARGET_DISK} (GPT: EFI + Btrfs)"

    umount -R /mnt 2>/dev/null || true
    swapoff -a 2>/dev/null || true

    wipefs -af "${TARGET_DISK}"
    sgdisk --zap-all "${TARGET_DISK}"
    parted -s "${TARGET_DISK}" mklabel gpt
    parted -s "${TARGET_DISK}" mkpart EFI fat32 1MiB 1025MiB
    parted -s "${TARGET_DISK}" set 1 esp on
    parted -s "${TARGET_DISK}" mkpart ARCH btrfs 1025MiB 100%

    partprobe "${TARGET_DISK}"
    udevadm settle

    local efi_part root_part
    efi_part="$(partition_path "${TARGET_DISK}" 1)"
    root_part="$(partition_path "${TARGET_DISK}" 2)"
    [[ -b "${efi_part}" && -b "${root_part}" ]] || die "Partitions not found after partitioning (${efi_part}, ${root_part})."

    log_info "Formatting ${efi_part} as FAT32 and ${root_part} as Btrfs..."
    mkfs.fat -F32 -n EFI "${efi_part}"
    mkfs.btrfs -f -L ARCH "${root_part}"

    log_info "Creating Btrfs subvolumes (@, @home, @log, @pkg, @docker, @snapshots)..."
    mount "${root_part}" /mnt
    btrfs subvolume create /mnt/@
    btrfs subvolume create /mnt/@home
    btrfs subvolume create /mnt/@log
    btrfs subvolume create /mnt/@pkg
    btrfs subvolume create /mnt/@docker
    btrfs subvolume create /mnt/@snapshots
    umount /mnt

    local btrfs_opts="rw,noatime,compress=zstd:1,discard=async"
    mount -o "${btrfs_opts},subvol=@" "${root_part}" /mnt

    mkdir -p /mnt/{efi,home,var/log,var/cache/pacman/pkg,var/lib/docker,.snapshots}
    mount -o "${btrfs_opts},subvol=@home" "${root_part}" /mnt/home
    mount -o "${btrfs_opts},subvol=@log" "${root_part}" /mnt/var/log
    mount -o "${btrfs_opts},subvol=@pkg" "${root_part}" /mnt/var/cache/pacman/pkg
    mount -o "${btrfs_opts},subvol=@docker" "${root_part}" /mnt/var/lib/docker
    mount -o "${btrfs_opts},subvol=@snapshots" "${root_part}" /mnt/.snapshots
    mount -o rw,noatime "${efi_part}" /mnt/efi

    log_ok "Filesystems formatted and mounted under /mnt."
}

install_base_system() {
    log_section "Installing Arch Linux base system via pacstrap"

    local cpu_vendor ucode_pkg=""
    cpu_vendor="$(detect_cpu_vendor)"
    case "${cpu_vendor}" in
        amd)   ucode_pkg="amd-ucode" ;;
        intel) ucode_pkg="intel-ucode" ;;
        *)     log_warn "Unknown CPU vendor; skipping microcode package." ;;
    esac

    local -a base_pkgs=(
        base
        base-devel
        linux
        linux-lts
        linux-firmware
        btrfs-progs
        grub
        efibootmgr
        grub-btrfs
        inotify-tools
        snapper
        snap-pac
        networkmanager
        zram-generator
        sudo
        git
        neovim
        bash-completion
        reflector
    )
    [[ -n "${ucode_pkg}" ]] && base_pkgs+=("${ucode_pkg}")

    pacstrap -K /mnt "${base_pkgs[@]}"

    log_info "Generating /etc/fstab..."
    genfstab -U /mnt >> /mnt/etc/fstab
}

configure_target_files() {
    log_section "Writing system configuration files (zram, sysctl, pacman)"

    configure_pacman_conf /mnt/etc/pacman.conf

    mkdir -p /mnt/etc/systemd /mnt/etc/sysctl.d
    cat > /mnt/etc/systemd/zram-generator.conf <<EOF
[zram0]
zram-size = min(ram, ${ZRAM_SIZE_MB:-8192})
compression-algorithm = zstd
swap-priority = 100
EOF

    cat > /mnt/etc/sysctl.d/99-zram.conf <<'EOF'
vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
EOF

    # Copy repository into /mnt/root/ArchLinuxSetup so chroot.sh can install it for the new user
    rm -rf /mnt/root/ArchLinuxSetup
    cp -a "${SCRIPT_DIR}" /mnt/root/ArchLinuxSetup
}

run_chroot_setup() {
    log_section "Entering arch-chroot to finalize base configuration"

    local cpu_vendor
    cpu_vendor="$(detect_cpu_vendor)"

    arch-chroot /mnt /usr/bin/env \
        USERNAME="${USERNAME}" \
        USER_PASSWORD="${USER_PASSWORD}" \
        HOSTNAME="${HOSTNAME}" \
        TIMEZONE="${TIMEZONE}" \
        LOCALE="${LOCALE:-en_US.UTF-8}" \
        KEYMAP="${KEYMAP:-us}" \
        CPU_VENDOR="${cpu_vendor}" \
        AUTO_RUN_STAGE2="${AUTO_RUN_STAGE2:-true}" \
        /bin/bash /root/ArchLinuxSetup/scripts/chroot.sh

    unset USER_PASSWORD USER_PASSWORD_CONFIRM
    rm -rf /mnt/root/ArchLinuxSetup
}

finish_install() {
    log_section "Stage 1 Complete"
    cp -f "${LOG_FILE}" "/mnt/home/${USERNAME}/ArchLinuxSetup/install-stage1.log" || true
    chown "${USERNAME}:${USERNAME}" "/mnt/home/${USERNAME}/ArchLinuxSetup/install-stage1.log" || true

    umount -R /mnt
    log_ok "All filesystems unmounted cleanly."
    echo
    log_info "Next steps:"
    log_info "  1. Remove the USB installation medium and run: reboot"
    log_info "  2. Log in as '${USERNAME}'."
    if [[ "${AUTO_RUN_STAGE2:-true}" == "true" ]]; then
        log_info "  3. Stage 2 (Hyprland + apps + laptop tuning) will start automatically on first login."
    else
        log_info "  3. Run: ~/ArchLinuxSetup/post-install.sh"
    fi
}

main() {
    load_config "${SCRIPT_DIR}"
    preflight_checks
    prompt_missing_inputs
    prepare_live_pacman
    partition_and_mount
    install_base_system
    configure_target_files
    run_chroot_setup
    finish_install
}

main "$@"
