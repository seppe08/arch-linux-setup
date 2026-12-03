#!/usr/bin/env bash
# Stage 1: Arkyon Live ISO Installer (gum configurator + progress dashboard)
# Partitions disk (GPT + EFI + optional LUKS2 + Btrfs subvolumes), installs system image,
# configures chroot environment (Plymouth + Limine/GRUB + SDDM), validates boot, and finishes.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/scripts/lib.sh"
# shellcheck source=scripts/tui.sh
source "${SCRIPT_DIR}/scripts/tui.sh"

ROOT_IMAGE="${ARKYON_ROOT_IMAGE:-/usr/share/arkyon-iso/arkyon-root.sfs}"
IMAGE_MODE="false"
[[ -f "${ROOT_IMAGE}" ]] && IMAGE_MODE="true"

DRY_RUN="false"
for arg in "$@"; do
    case "${arg}" in
        --dry-run|--preview) DRY_RUN="true" ;;
        -h|--help)
            cat <<'EOF'
Usage: ./install.sh [--dry-run|--preview]
  --dry-run, --preview   Run the interactive wizard and simulated progress dashboard without touching disks.
EOF
            exit 0
            ;;
        *) die "Unknown option: ${arg}" ;;
    esac
done

LOG_FILE="${SCRIPT_DIR}/install-stage1.log"
[[ -w /var/log && "${IMAGE_MODE}" == "true" ]] && LOG_FILE="/var/log/arkyon-install.log"
: > "${LOG_FILE}" 2>/dev/null || true

run_logged_phase() {
    local step="$1"
    local total="$2"
    local label="$3"
    shift 3

    tui_banner "${SCRIPT_DIR}" "Arkyon  •  Installing onto ${TARGET_DISK}"
    tui_progress_bar "${step}" "${total}" "${label}"

    if [[ "${TUI_HAS_GUM}" -eq 1 && -t 1 ]]; then
        local rc=0
        "$@" >>"${LOG_FILE}" 2>&1 &
        local pid=$!
        echo
        gum spin --spinner pulse --title "  ${label}..." -- bash -c "while kill -0 ${pid} 2>/dev/null; do sleep 0.2; done" </dev/tty || true
        wait "${pid}" || rc=$?
        if [[ ${rc} -ne 0 ]]; then
            echo
            log_error "Phase failed (${label}). Last 30 lines of ${LOG_FILE}:"
            tail -n 30 "${LOG_FILE}" >&2 || true
            exit "${rc}"
        fi
    else
        "$@" 2>&1 | tee -a "${LOG_FILE}"
    fi
}

preflight_checks() {
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_warn "DRY-RUN mode enabled: skipping root/UEFI/disk checks; no changes will be written."
        return 0
    fi

    [[ "${EUID}" -eq 0 ]] || die "install.sh must be run as root from the Arch Linux Live ISO."
    [[ -d /sys/firmware/efi/efivars ]] || die "System is not booted in UEFI mode. Enable UEFI (and disable CSM/Legacy boot)."

    if [[ "${IMAGE_MODE}" != "true" ]]; then
        if ! curl -fsI --max-time 5 https://archlinux.org >/dev/null 2>&1; then
            die "No internet connection detected. Connect via Ethernet or iwctl before running install.sh."
        fi
    fi
    timedatectl set-ntp true >/dev/null 2>&1 || true
}

choose_target_disk() {
    local -a disk_lines=()
    while IFS= read -r line; do
        [[ -n "${line}" ]] && disk_lines+=("${line}")
    done < <(lsblk -dpno NAME,SIZE,MODEL,TRAN 2>/dev/null | grep -E '^/dev/(nvme|sd|vd|mmcblk)' || true)

    if [[ "${DRY_RUN}" == "true" && ${#disk_lines[@]} -eq 0 ]]; then
        disk_lines=("/dev/nvme0n1  512G  Preview NVMe SSD  nvme" "/dev/vda      128G  Preview VirtIO Disk virtio")
    fi

    [[ ${#disk_lines[@]} -gt 0 ]] || die "No suitable installation disks found."

    if [[ "${IMAGE_MODE}" == "true" ]]; then
        local disk_pick
        disk_pick="$(tui_choose "Select Target Installation Disk (ALL DATA WILL BE ERASED)" "${disk_lines[@]}")"
        TARGET_DISK="${disk_pick%% *}"
        return 0
    fi

    if [[ -n "${TARGET_DISK:-}" ]]; then
        if tui_confirm "Use configured target disk ${TARGET_DISK}?" true; then
            return 0
        fi
    fi

    local selected
    selected="$(tui_choose "Select Target Installation Disk (ALL DATA WILL BE ERASED)" "${disk_lines[@]}")"
    TARGET_DISK="${selected%% *}"
}

prompt_missing_inputs() {
    tui_ensure_gum
    tui_greeter "${SCRIPT_DIR}"

    if [[ "${IMAGE_MODE}" == "true" ]]; then
        USERNAME="${USERNAME:-}"
        HOSTNAME="${HOSTNAME:-}"
        KEYMAP="${KEYMAP:-}"
    fi

    tui_banner "${SCRIPT_DIR}" "Step 1 of 6  •  Keyboard Layout"
    if [[ -z "${KEYMAP:-}" ]]; then
        KEYMAP="$(tui_choose "Keyboard layout" "us" "uk" "de-latin1" "fr-latin1" "es" "be-latin1" "nl" "pt-latin1" "it" "dvorak" "colemak")"
    fi
    [[ "${DRY_RUN}" != "true" ]] && loadkeys "${KEYMAP}" 2>/dev/null || true

    tui_banner "${SCRIPT_DIR}" "Step 2 of 6  •  Create Your User Account"
    if [[ -z "${USERNAME:-}" ]]; then
        while true; do
            USERNAME="$(tui_input "Username (lowercase)" "")"
            if [[ "${USERNAME}" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
                break
            fi
            log_warn "Invalid username. Use lowercase letters, digits, '-' or '_' starting with a letter."
        done
    fi

    if [[ -z "${HOSTNAME:-}" ]]; then
        HOSTNAME="$(tui_input "Hostname" "arkyon")"
        HOSTNAME="${HOSTNAME:-arkyon}"
    fi

    while true; do
        USER_PASSWORD="$(tui_password "Password for '${USERNAME}' (and root)")"
        local pw_confirm=""
        pw_confirm="$(tui_password "Confirm password")"
        if [[ -z "${USER_PASSWORD}" ]]; then
            log_warn "Password cannot be empty."
        elif [[ "${USER_PASSWORD}" != "${pw_confirm}" ]]; then
            log_warn "Passwords do not match. Try again."
        else
            break
        fi
    done

    tui_banner "${SCRIPT_DIR}" "Step 3 of 6  •  Timezone & Clock"
    if [[ -z "${TIMEZONE:-}" ]]; then
        local detected_tz=""
        detected_tz="$(curl -fsSL --max-time 4 https://ipapi.co/timezone 2>/dev/null || true)"
        if [[ -n "${detected_tz}" && -f "/usr/share/zoneinfo/${detected_tz}" ]]; then
            TIMEZONE="$(tui_input "Timezone (detected ${detected_tz})" "${detected_tz}")"
        else
            TIMEZONE="$(tui_input "Timezone (e.g. Asia/Kolkata, Europe/Brussels, UTC)" "UTC")"
        fi
    fi
    if [[ "${DRY_RUN}" != "true" ]]; then
        [[ -f "/usr/share/zoneinfo/${TIMEZONE}" ]] || die "Invalid timezone: ${TIMEZONE}"
    fi

    tui_banner "${SCRIPT_DIR}" "Step 4 of 6  •  Target Disk & Bootloader"
    choose_target_disk
    if [[ "${DRY_RUN}" != "true" ]]; then
        [[ -b "${TARGET_DISK}" ]] || die "Target disk is not a valid block device: ${TARGET_DISK}"
    fi

    BOOTLOADER="$(tui_choose "Select UEFI Bootloader (recommended: limine)" "limine" "grub")"

    if tui_confirm "Enable LUKS2 full-disk encryption on ${TARGET_DISK}?" "$([[ "${ENABLE_LUKS:-false}" == "true" ]] && echo true || echo false)"; then
        ENABLE_LUKS="true"
        while true; do
            LUKS_PASSWORD="$(tui_password "LUKS2 disk encryption passphrase")"
            local luks_confirm=""
            luks_confirm="$(tui_password "Confirm LUKS2 passphrase")"
            if [[ -z "${LUKS_PASSWORD}" ]]; then
                log_warn "Encryption passphrase cannot be empty."
            elif [[ "${LUKS_PASSWORD}" != "${luks_confirm}" ]]; then
                log_warn "Passphrases do not match. Try again."
            else
                break
            fi
        done
    else
        ENABLE_LUKS="false"
        LUKS_PASSWORD=""
    fi

    tui_banner "${SCRIPT_DIR}" "Step 5 of 6  •  Initial Theme Preset"
    local -a theme_ids=()
    if [[ -d "${SCRIPT_DIR}/themes" ]]; then
        local d
        for d in "${SCRIPT_DIR}"/themes/*; do
            [[ -f "${d}/colors.toml" ]] && theme_ids+=("$(basename "${d}")")
        done
    fi
    if [[ ${#theme_ids[@]} -gt 0 ]]; then
        THEME_PRESET="$(tui_choose "Select initial desktop theme (configured: ${THEME_PRESET:-tokyo-night})" "${theme_ids[@]}")"
    fi

    tui_banner "${SCRIPT_DIR}" "Step 6 of 6  •  Review Installation Plan"
    tui_summary_card "Installation Summary" \
        "User / Host  : ${USERNAME}@${HOSTNAME}" \
        "Locale / TZ  : ${LOCALE:-en_US.UTF-8} (${KEYMAP:-us}) • ${TIMEZONE}" \
        "Target Disk  : ${TARGET_DISK}" \
        "Filesystem   : Btrfs (zstd:1, @, @home, @log, @pkg, @docker, @snapshots)" \
        "Encryption   : $([[ "${ENABLE_LUKS}" == "true" ]] && echo "LUKS2 (Argon2id)" || echo "Disabled")" \
        "Bootloader   : ${BOOTLOADER^^} + Plymouth (arkyon) + SDDM" \
        "Theme Preset : ${THEME_PRESET:-tokyo-night}"

    if [[ "${DRY_RUN}" == "true" ]]; then
        tui_confirm "Run simulated install dashboard preview?" true || die "Preview cancelled."
        return 0
    fi

    echo
    local confirm=""
    confirm="$(tui_input "Type 'WIPE ${TARGET_DISK}' to begin installation" "")"
    [[ "${confirm}" == "WIPE ${TARGET_DISK}" ]] || die "Aborted by user."
}

esp_mount_point() {
    if [[ "${BOOTLOADER:-limine}" == "limine" || "${ENABLE_LUKS:-false}" == "true" ]]; then
        echo "/boot"
    else
        echo "/efi"
    fi
}

prepare_live_pacman() {
    if [[ "${IMAGE_MODE}" == "true" ]]; then
        log_info "Using offline Arkyon system image (${ROOT_IMAGE})."
        return 0
    fi
    configure_pacman_conf /etc/pacman.conf
    if [[ -n "${REFLECTOR_COUNTRIES:-}" ]] && command -v reflector >/dev/null 2>&1; then
        reflector --country "${REFLECTOR_COUNTRIES}" --latest 10 --protocol https --sort rate --save /etc/pacman.d/mirrorlist || true
    fi
    pacman -Sy --noconfirm archlinux-keyring
}

partition_and_mount() {
    local esp_mount
    esp_mount="$(esp_mount_point)"
    local esp_end="1025MiB"
    [[ "${esp_mount}" == "/boot" ]] && esp_end="2049MiB"

    umount -R /mnt 2>/dev/null || true
    swapoff -a 2>/dev/null || true
    cryptsetup close cryptroot 2>/dev/null || true

    wipefs -af "${TARGET_DISK}"
    sgdisk --zap-all "${TARGET_DISK}"
    parted -s "${TARGET_DISK}" mklabel gpt
    parted -s "${TARGET_DISK}" mkpart EFI fat32 1MiB "${esp_end}"
    parted -s "${TARGET_DISK}" set 1 esp on
    parted -s "${TARGET_DISK}" mkpart ARCH btrfs "${esp_end}" 100%

    partprobe "${TARGET_DISK}"
    udevadm settle

    local efi_part root_part
    efi_part="$(partition_path "${TARGET_DISK}" 1)"
    root_part="$(partition_path "${TARGET_DISK}" 2)"
    [[ -b "${efi_part}" && -b "${root_part}" ]] || die "Partitions not found after partitioning (${efi_part}, ${root_part})."

    log_info "Formatting ${efi_part} as FAT32..."
    mkfs.fat -F32 -n EFI "${efi_part}"

    local btrfs_dev="${root_part}"
    if [[ "${ENABLE_LUKS:-false}" == "true" ]]; then
        log_info "Encrypting ${root_part} with LUKS2..."
        printf '%s' "${LUKS_PASSWORD}" | cryptsetup luksFormat --type luks2 --batch-mode --key-file - "${root_part}"
        printf '%s' "${LUKS_PASSWORD}" | cryptsetup open --key-file - "${root_part}" cryptroot
        btrfs_dev="/dev/mapper/cryptroot"
    fi

    log_info "Formatting ${btrfs_dev} as Btrfs and creating subvolumes..."
    mkfs.btrfs -f -L ARCH "${btrfs_dev}"

    mount "${btrfs_dev}" /mnt
    btrfs subvolume create /mnt/@
    btrfs subvolume create /mnt/@home
    btrfs subvolume create /mnt/@log
    btrfs subvolume create /mnt/@pkg
    btrfs subvolume create /mnt/@docker
    btrfs subvolume create /mnt/@snapshots
    umount /mnt

    local btrfs_opts="rw,noatime,compress=zstd:1,discard=async"
    mount -o "${btrfs_opts},subvol=@" "${btrfs_dev}" /mnt

    mkdir -p /mnt/{home,var/log,var/cache/pacman/pkg,var/lib/docker,.snapshots}
    mkdir -p "/mnt${esp_mount}"
    mount -o "${btrfs_opts},subvol=@home" "${btrfs_dev}" /mnt/home
    mount -o "${btrfs_opts},subvol=@log" "${btrfs_dev}" /mnt/var/log
    mount -o "${btrfs_opts},subvol=@pkg" "${btrfs_dev}" /mnt/var/cache/pacman/pkg
    mount -o "${btrfs_opts},subvol=@docker" "${btrfs_dev}" /mnt/var/lib/docker
    mount -o "${btrfs_opts},subvol=@snapshots" "${btrfs_dev}" /mnt/.snapshots
    if [[ "${IMAGE_MODE}" != "true" ]]; then
        mount -o rw,noatime "${efi_part}" "/mnt${esp_mount}"
    fi

    ROOT_PART_UUID="$(blkid -s UUID -o value "${root_part}")"
    BTRFS_UUID="$(blkid -s UUID -o value "${btrfs_dev}")"
    ESP_MOUNT="${esp_mount}"
    [[ -n "${BTRFS_UUID}" && -n "${ROOT_PART_UUID}" ]] || die "Failed to read filesystem UUIDs (${BTRFS_UUID}, ${ROOT_PART_UUID})."

    cat > /run/arkyon-target.env <<EOF
EFI_PART="${efi_part}"
ROOT_PART_UUID="${ROOT_PART_UUID}"
BTRFS_UUID="${BTRFS_UUID}"
ESP_MOUNT="${ESP_MOUNT}"
EOF

    log_ok "Filesystems formatted and mounted under /mnt (ESP -> ${ESP_MOUNT}, BTRFS_UUID=${BTRFS_UUID})."
}

install_base_system() {
    if [[ "${IMAGE_MODE}" == "true" ]]; then
        # shellcheck source=/dev/null
        [[ -f /run/arkyon-target.env ]] && source /run/arkyon-target.env
        log_info "Extracting pre-baked Arkyon system image (${ROOT_IMAGE}) -> /mnt..."
        unsquashfs -f -d /mnt "${ROOT_IMAGE}"

        if [[ -n "${EFI_PART:-}" && -n "${ESP_MOUNT:-}" ]]; then
            local boot_stage=""
            if [[ "${ESP_MOUNT}" == "/boot" && -d /mnt/boot ]]; then
                boot_stage="$(mktemp -d /tmp/arkyon-boot.XXXXXX)"
                mv /mnt/boot/* "${boot_stage}/" 2>/dev/null || true
            fi
            mkdir -p "/mnt${ESP_MOUNT}"
            mount -o rw,noatime "${EFI_PART}" "/mnt${ESP_MOUNT}"
            if [[ -n "${boot_stage}" ]]; then
                cp -a "${boot_stage}/." "/mnt${ESP_MOUNT}/" 2>/dev/null || true
                rm -rf "${boot_stage}"
            fi
        fi

        log_info "Generating /etc/fstab..."
        : > /mnt/etc/fstab
        genfstab -U /mnt >> /mnt/etc/fstab
        return 0
    fi

    local cpu_vendor ucode_pkg=""
    cpu_vendor="$(detect_cpu_vendor)"
    case "${cpu_vendor}" in
        amd)   ucode_pkg="amd-ucode" ;;
        intel) ucode_pkg="intel-ucode" ;;
    esac

    local -a base_pkgs=(
        base base-devel linux linux-firmware btrfs-progs efibootmgr
        snapper snap-pac inotify-tools networkmanager zram-generator
        sudo git neovim python bash-completion reflector gum
    )
    if [[ "${BOOTLOADER:-limine}" == "limine" ]]; then
        base_pkgs+=(limine)
    else
        base_pkgs+=(grub grub-btrfs)
    fi
    [[ "${ENABLE_LUKS:-false}" == "true" ]] && base_pkgs+=(cryptsetup)
    [[ "${ENABLE_PLYMOUTH:-true}" == "true" ]] && base_pkgs+=(plymouth)
    [[ -n "${ucode_pkg}" ]] && base_pkgs+=("${ucode_pkg}")

    pacstrap -K /mnt "${base_pkgs[@]}"
    genfstab -U /mnt >> /mnt/etc/fstab
}

configure_target_files() {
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

    rm -rf /mnt/root/ArchLinuxSetup
    cp -a "${SCRIPT_DIR}" /mnt/root/ArchLinuxSetup
    sed -i "s|^BOOTLOADER=.*|BOOTLOADER=\"${BOOTLOADER:-limine}\"|" /mnt/root/ArchLinuxSetup/config.env
    sed -i "s|^ENABLE_LUKS=.*|ENABLE_LUKS=\"${ENABLE_LUKS:-false}\"|" /mnt/root/ArchLinuxSetup/config.env
    sed -i "s|^ENABLE_PLYMOUTH=.*|ENABLE_PLYMOUTH=\"${ENABLE_PLYMOUTH:-true}\"|" /mnt/root/ArchLinuxSetup/config.env
    sed -i "s|^THEME_PRESET=.*|THEME_PRESET=\"${THEME_PRESET:-tokyo-night}\"|" /mnt/root/ArchLinuxSetup/config.env
}

run_chroot_setup() {
    # shellcheck source=/dev/null
    [[ -f /run/arkyon-target.env ]] && source /run/arkyon-target.env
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
        TARGET_DISK="${TARGET_DISK}" \
        BOOTLOADER="${BOOTLOADER:-limine}" \
        ENABLE_LUKS="${ENABLE_LUKS:-false}" \
        ENABLE_PLYMOUTH="${ENABLE_PLYMOUTH:-true}" \
        ENABLE_AUTOLOGIN="${ENABLE_AUTOLOGIN:-true}" \
        LOCK_ON_AUTOLOGIN="${LOCK_ON_AUTOLOGIN:-auto}" \
        THEME_PRESET="${THEME_PRESET:-tokyo-night}" \
        SNAPPER_NUMBER_LIMIT="${SNAPPER_NUMBER_LIMIT:-10}" \
        SNAPPER_TIMELINE_LIMIT_HOURLY="${SNAPPER_TIMELINE_LIMIT_HOURLY:-4}" \
        SNAPPER_TIMELINE_LIMIT_DAILY="${SNAPPER_TIMELINE_LIMIT_DAILY:-4}" \
        SNAPPER_TIMELINE_LIMIT_WEEKLY="${SNAPPER_TIMELINE_LIMIT_WEEKLY:-2}" \
        SNAPPER_TIMELINE_LIMIT_MONTHLY="${SNAPPER_TIMELINE_LIMIT_MONTHLY:-1}" \
        SNAPPER_TIMELINE_LIMIT_YEARLY="${SNAPPER_TIMELINE_LIMIT_YEARLY:-0}" \
        IMAGE_MODE="${IMAGE_MODE}" \
        ESP_MOUNT="${ESP_MOUNT:-/boot}" \
        ROOT_PART_UUID="${ROOT_PART_UUID:-}" \
        BTRFS_UUID="${BTRFS_UUID:-}" \
        AUTO_RUN_STAGE2="${AUTO_RUN_STAGE2:-true}" \
        /bin/bash /root/ArchLinuxSetup/scripts/chroot.sh

    unset USER_PASSWORD LUKS_PASSWORD
    rm -rf /mnt/root/ArchLinuxSetup
}

validate_boot() {
    # shellcheck source=/dev/null
    [[ -f /run/arkyon-target.env ]] && source /run/arkyon-target.env
    local esp="/mnt${ESP_MOUNT:-/boot}"

    [[ -f /mnt/boot/vmlinuz-linux ]] || die "Boot validation failed: missing /mnt/boot/vmlinuz-linux"
    [[ -f /mnt/boot/initramfs-linux.img ]] || die "Boot validation failed: missing /mnt/boot/initramfs-linux.img"
    [[ -f "${esp}/EFI/BOOT/BOOTX64.EFI" ]] || die "Boot validation failed: missing ${esp}/EFI/BOOT/BOOTX64.EFI"

    if [[ "${BOOTLOADER:-limine}" == "limine" ]]; then
        [[ -f "${esp}/limine/limine.conf" ]] || die "Boot validation failed: missing ${esp}/limine/limine.conf"
        grep -qE 'root=UUID=[0-9a-fA-F-]{8,}|root=/dev/mapper/cryptroot' "${esp}/limine/limine.conf" || \
            die "Boot validation failed: invalid root= in ${esp}/limine/limine.conf"
    else
        [[ -f /mnt/boot/grub/grub.cfg ]] || die "Boot validation failed: missing /mnt/boot/grub/grub.cfg"
    fi

    if [[ "${IMAGE_MODE}" == "true" ]]; then
        [[ -f /mnt/usr/share/arkyon/shell/shell.qml ]] || die "Boot validation failed: missing /usr/share/arkyon/shell/shell.qml"
    fi
    log_ok "Bootloader, initramfs, and root UUID verified cleanly."
}

finish_install() {
    cp -f "${LOG_FILE}" "/mnt/home/${USERNAME}/ArchLinuxSetup/install-stage1.log" || true
    arch-chroot /mnt chown "${USERNAME}:${USERNAME}" "/home/${USERNAME}/ArchLinuxSetup/install-stage1.log" || true

    umount -R /mnt
    if [[ "${ENABLE_LUKS:-false}" == "true" ]]; then
        cryptsetup close cryptroot || true
    fi
    log_ok "All filesystems unmounted cleanly."
}

print_completion_card() {
    local elapsed_sec="$1"
    local mins=$(( elapsed_sec / 60 ))
    local secs=$(( elapsed_sec % 60 ))
    local duration="${secs}s"
    (( mins > 0 )) && duration="${mins}m ${secs}s"

    tui_banner "${SCRIPT_DIR}" "Arkyon Installed in ${duration}"
    if [[ "${IMAGE_MODE}" == "true" ]]; then
        tui_summary_card "Ready to Boot Arkyon" \
            "1. Remove installation media and reboot." \
            "2. Boots via Plymouth -> SDDM -> Hyprland + Arkyon Shell (Theme: ${THEME_PRESET:-tokyo-night})."
        if [[ -t 0 && -t 1 && "${DRY_RUN}" != "true" ]]; then
            if tui_confirm "Reboot into Arkyon now?" true; then
                systemctl reboot
            fi
        fi
    else
        tui_summary_card "Stage 1 Complete" \
            "1. Remove installation medium and reboot." \
            "2. Log in as '${USERNAME}' to launch Stage 2."
    fi
}

run_dry_preview() {
    local -a phases=(
        "Preparing package manager & environment"
        "Partitioning ${TARGET_DISK} (EFI + Btrfs${ENABLE_LUKS:+, LUKS=${ENABLE_LUKS}})"
        "Extracting Arkyon system image"
        "Writing zram, sysctl, and target config"
        "Configuring chroot, Plymouth, SDDM, and ${BOOTLOADER^^}"
        "Validating bootloader & initramfs"
        "Finalizing filesystems"
    )
    local total=${#phases[@]} i=1 p
    for p in "${phases[@]}"; do
        tui_banner "${SCRIPT_DIR}" "Arkyon  •  Simulated Installation Dashboard"
        tui_progress_bar "${i}" "${total}" "${p}"
        sleep 0.45
        ((i++))
    done
    print_completion_card 3
}

main() {
    local start_ts=$SECONDS
    tui_init_console
    load_config "${SCRIPT_DIR}"
    preflight_checks
    prompt_missing_inputs

    if [[ "${DRY_RUN}" == "true" ]]; then
        run_dry_preview
        return 0
    fi

    local total=7
    run_logged_phase 1 "${total}" "Preparing package manager & environment" prepare_live_pacman
    run_logged_phase 2 "${total}" "Partitioning ${TARGET_DISK} and creating Btrfs subvolumes" partition_and_mount
    run_logged_phase 3 "${total}" "$([[ "${IMAGE_MODE}" == "true" ]] && echo "Extracting Arkyon system image" || echo "Installing Arch Linux base system")" install_base_system
    run_logged_phase 4 "${total}" "Writing zram, sysctl, and target config" configure_target_files
    run_logged_phase 5 "${total}" "Configuring chroot, Plymouth, SDDM, and ${BOOTLOADER^^}" run_chroot_setup
    run_logged_phase 6 "${total}" "Validating bootloader, kernel, and root UUID" validate_boot
    run_logged_phase 7 "${total}" "Finalizing filesystems and cleaning up" finish_install
    print_completion_card "$(( SECONDS - start_ts ))"
}

main "$@"
