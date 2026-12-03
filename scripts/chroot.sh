#!/usr/bin/env bash
# Runs inside arch-chroot during Stage 1.
# Configures locale, timezone, hostname, users, Plymouth (arkyon), initramfs,
# bootloader (Limine / GRUB), SDDM (arkyon Wayland greeter), and theme state.

set -euo pipefail

REPO_SRC="/root/ArchLinuxSetup"
# shellcheck source=scripts/lib.sh
source "${REPO_SRC}/scripts/lib.sh"

log_section "Configuring timezone, locale, and console keymap"
ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
hwclock --systohc

sed -i "s/^#${LOCALE}/${LOCALE}/" /etc/locale.gen
if ! grep -q "^${LOCALE}" /etc/locale.gen; then
    echo "${LOCALE} UTF-8" >> /etc/locale.gen
fi
locale-gen
echo "LANG=${LOCALE}" > /etc/locale.conf
cat > /etc/vconsole.conf <<EOF
KEYMAP=${KEYMAP}
XKBLAYOUT=${KEYMAP%%-*}
EOF

log_section "Configuring hostname, release identity, and hosts"
echo "${HOSTNAME}" > /etc/hostname
cat > /etc/arkyon-release <<'EOF'
Arkyon Linux (Arch + Hyprland + Quickshell)
EOF
cat > /etc/issue <<'EOF'
Arkyon \r (\l)

EOF
cat > /etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${HOSTNAME}.localdomain ${HOSTNAME}
EOF

log_section "Creating user '${USERNAME}' and configuring sudo"
if ! id -u "${USERNAME}" >/dev/null 2>&1; then
    useradd -m -G wheel,video,input,audio -s /bin/bash "${USERNAME}"
fi
if getent group docker >/dev/null 2>&1; then
    usermod -aG docker "${USERNAME}" || true
fi
printf '%s:%s\n' "${USERNAME}" "${USER_PASSWORD}" | chpasswd
printf 'root:%s\n' "${USER_PASSWORD}" | chpasswd

cat > /etc/sudoers.d/10-wheel <<'EOF'
%wheel ALL=(ALL:ALL) ALL
EOF
chmod 0440 /etc/sudoers.d/10-wheel

if [[ "${ENABLE_PLYMOUTH:-true}" == "true" ]] && command -v plymouth-set-default-theme >/dev/null 2>&1; then
    log_section "Configuring Arkyon Plymouth boot splash"
    if [[ -d /usr/share/plymouth/themes/arkyon ]] && plymouth-set-default-theme -l | grep -qx 'arkyon'; then
        plymouth-set-default-theme arkyon || true
    elif plymouth-set-default-theme -l | grep -qx 'spinner'; then
        plymouth-set-default-theme spinner || true
    fi
fi

log_section "Building initramfs (Btrfs${ENABLE_LUKS:+, LUKS=${ENABLE_LUKS}}${ENABLE_PLYMOUTH:+, Plymouth=${ENABLE_PLYMOUTH}})"
if ! grep -q '^BINARIES=.*btrfs' /etc/mkinitcpio.conf; then
    sed -i 's/^BINARIES=(\(.*\))/BINARIES=(\1 btrfs)/' /etc/mkinitcpio.conf
    sed -i 's/^BINARIES=( /BINARIES=(/' /etc/mkinitcpio.conf
fi

hooks=("base" "udev")
if [[ "${ENABLE_PLYMOUTH:-true}" == "true" ]] && command -v plymouth >/dev/null 2>&1; then
    hooks+=("plymouth")
fi
hooks+=("autodetect" "microcode" "modconf" "kms" "keyboard" "keymap" "consolefont" "block")
if [[ "${ENABLE_LUKS:-false}" == "true" ]]; then
    hooks+=("encrypt")
fi
hooks+=("filesystems" "fsck")

sed -i "s/^HOOKS=.*/HOOKS=(${hooks[*]})/" /etc/mkinitcpio.conf
mkinitcpio -P

[[ -n "${BTRFS_UUID:-}" ]] || die "BTRFS_UUID is empty in chroot! Aborting bootloader config."

kernel_cmdline="root=UUID=${BTRFS_UUID} rootflags=subvol=@ rw rootwait"
if [[ "${ENABLE_LUKS:-false}" == "true" ]]; then
    [[ -n "${ROOT_PART_UUID:-}" ]] || die "ROOT_PART_UUID is empty for LUKS!"
    kernel_cmdline="cryptdevice=UUID=${ROOT_PART_UUID}:cryptroot ${kernel_cmdline}"
fi
if [[ "${CPU_VENDOR:-}" == "amd" ]]; then
    kernel_cmdline="${kernel_cmdline} amd_pstate=active"
fi
if [[ "${ENABLE_PLYMOUTH:-true}" == "true" ]]; then
    kernel_cmdline="${kernel_cmdline} quiet splash loglevel=3 rd.udev.log_level=3 vt.global_cursor_default=0"
fi

ESP_MOUNT="${ESP_MOUNT:-/boot}"
BOOT_STRATEGY="${BOOTLOADER:-limine}"

install_limine() {
    log_section "Installing Limine UEFI bootloader on ${ESP_MOUNT}"
    mkdir -p "${ESP_MOUNT}/EFI/BOOT" "${ESP_MOUNT}/EFI/limine" "${ESP_MOUNT}/limine"

    local limine_efi=""
    for cand in /usr/share/limine/BOOTX64.EFI /usr/share/limine/BOOTX64.efi; do
        if [[ -f "${cand}" ]]; then
            limine_efi="${cand}"
            break
        fi
    done
    [[ -n "${limine_efi}" ]] || die "Limine BOOTX64.EFI not found under /usr/share/limine."

    cp -f "${limine_efi}" "${ESP_MOUNT}/EFI/BOOT/BOOTX64.EFI"
    cp -f "${limine_efi}" "${ESP_MOUNT}/EFI/limine/BOOTX64.EFI"

    if [[ -n "${TARGET_DISK:-}" ]]; then
        if ! efibootmgr | grep -qi "Arkyon (Limine)"; then
            efibootmgr --create --disk "${TARGET_DISK}" --part 1 \
                --label "Arkyon (Limine)" \
                --loader '\EFI\limine\BOOTX64.EFI' --unicode || \
                log_warn "Could not register NVRAM entry; fallback \\EFI\\BOOT\\BOOTX64.EFI is installed."
        fi
    fi

    local ucode_line=""
    if [[ -f /boot/amd-ucode.img ]]; then
        ucode_line="    module_path: boot():/amd-ucode.img"
    elif [[ -f /boot/intel-ucode.img ]]; then
        ucode_line="    module_path: boot():/intel-ucode.img"
    fi

    {
        if [[ -f /usr/share/arkyon/default/limine/limine.conf ]]; then
            cat /usr/share/arkyon/default/limine/limine.conf
        else
            cat <<'HDR'
timeout: 2
quiet: yes
default_entry: 1
interface_branding: Arkyon Bootloader
interface_branding_color: 9ece6a
term_background: 1a1b26
term_foreground: c0caf5
term_palette: 15161e;f7768e;9ece6a;e0af68;7aa2f7;bb9af7;7dcfff;a9b1d6
term_palette_bright: 414868;f7768e;9ece6a;e0af68;7aa2f7;bb9af7;7dcfff;c0caf5
HDR
        fi
        cat <<EOF

/Arkyon
    protocol: linux
    kernel_path: boot():/vmlinuz-linux
${ucode_line:+${ucode_line}
}    module_path: boot():/initramfs-linux.img
    cmdline: ${kernel_cmdline}

/Arkyon (Fallback)
    protocol: linux
    kernel_path: boot():/vmlinuz-linux
${ucode_line:+${ucode_line}
}    module_path: boot():/initramfs-linux-fallback.img
    cmdline: ${kernel_cmdline}
EOF
        if [[ -f /boot/vmlinuz-linux-lts && -f /boot/initramfs-linux-lts.img ]]; then
            cat <<EOF

/Arkyon (LTS)
    protocol: linux
    kernel_path: boot():/vmlinuz-linux-lts
${ucode_line:+${ucode_line}
}    module_path: boot():/initramfs-linux-lts.img
    cmdline: ${kernel_cmdline}
EOF
        fi
    } > "${ESP_MOUNT}/limine/limine.conf"
    cp -f "${ESP_MOUNT}/limine/limine.conf" "${ESP_MOUNT}/limine.conf"

    mkdir -p /etc/pacman.d/hooks
    cat > /etc/pacman.d/hooks/99-limine-update.hook <<EOF
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = limine

[Action]
Description = Updating Limine UEFI binaries on ${ESP_MOUNT}...
When = PostTransaction
Exec = /bin/sh -c 'cp -f /usr/share/limine/BOOTX64.EFI ${ESP_MOUNT}/EFI/BOOT/BOOTX64.EFI && cp -f /usr/share/limine/BOOTX64.EFI ${ESP_MOUNT}/EFI/limine/BOOTX64.EFI'
EOF
}

install_grub() {
    log_section "Installing GRUB UEFI bootloader on ${ESP_MOUNT}"
    sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT=\"${kernel_cmdline}\"|" /etc/default/grub
    grub-install --target=x86_64-efi --efi-directory="${ESP_MOUNT}" --bootloader-id=Arkyon
    grub-mkconfig -o /boot/grub/grub.cfg
}

case "${BOOT_STRATEGY}" in
    limine) install_limine ;;
    grub)   install_grub ;;
    *)      die "Unsupported BOOTLOADER='${BOOT_STRATEGY}' (expected 'limine' or 'grub')." ;;
esac

log_section "Enabling essential Stage 1 services"
systemctl enable NetworkManager.service

log_section "Staging ArchLinuxSetup for user '${USERNAME}'"
USER_HOME="/home/${USERNAME}"
TARGET_REPO="${USER_HOME}/ArchLinuxSetup"
rm -rf "${TARGET_REPO}"
cp -a "${REPO_SRC}" "${TARGET_REPO}"
chmod +x "${TARGET_REPO}/install.sh" "${TARGET_REPO}/post-install.sh" "${TARGET_REPO}"/scripts/*.sh
if [[ -d "${TARGET_REPO}/bin" ]]; then
    chmod +x "${TARGET_REPO}"/bin/*
fi

if [[ "${IMAGE_MODE:-false}" == "true" ]]; then
    log_section "Finalizing single-stage Arkyon desktop, SDDM, and Snapper"
    systemctl disable greetd.service 2>/dev/null || true
    systemctl enable sddm.service || true

    mkdir -p /etc/sddm.conf.d /var/lib/sddm
    cat > /etc/sddm.conf.d/10-wayland.conf <<'EOF'
[General]
DisplayServer=wayland

[Wayland]
CompositorCommand=start-hyprland -- --config /usr/share/sddm/hyprland.lua
EOF
    cat > /etc/sddm.conf.d/99-arkyon-login.conf <<'EOF'
[Theme]
Current=arkyon

[Users]
RememberLastUser=true
RememberLastSession=true
EOF

    if [[ "${ENABLE_AUTOLOGIN:-true}" == "true" ]]; then
        cat > /etc/sddm.conf.d/autologin.conf <<EOF
[Autologin]
User=${USERNAME}
Session=arkyon.desktop
EOF
    else
        rm -f /etc/sddm.conf.d/autologin.conf
    fi

    cat > /var/lib/sddm/state.conf <<EOF
[Last]
Session=arkyon.desktop
User=${USERNAME}
EOF
    chown -R sddm:sddm /var/lib/sddm 2>/dev/null || true

    # Deploy dotfiles & initial theme state for the new user
    chown -R "${USERNAME}:${USERNAME}" "${TARGET_REPO}"
    su - "${USERNAME}" -c "REPO_DIR='${TARGET_REPO}' ARKYON_PATH='/usr/share/arkyon' GVFS_DISABLE_FUSE=1 ARKYON_THEME_HEADLESS=1 bash '${TARGET_REPO}/scripts/04-dotfiles.sh'"
    umount -l "${USER_HOME}/.gvfs" 2>/dev/null || true

    mkdir -p "${USER_HOME}/.config/arkyon"
    lock_mode="${LOCK_ON_AUTOLOGIN:-auto}"
    if [[ "${ENABLE_AUTOLOGIN:-true}" == "true" ]] && { [[ "${lock_mode}" == "true" ]] || { [[ "${lock_mode}" == "auto" ]] && [[ "${ENABLE_LUKS:-false}" != "true" ]]; }; }; then
        touch "${USER_HOME}/.config/arkyon/lock-on-login"
    else
        rm -f "${USER_HOME}/.config/arkyon/lock-on-login"
    fi

    # Initialize Snapper + factory-baseline snapshot on Btrfs root (best-effort inside chroot)
    if command -v snapper >/dev/null 2>&1 && ! snapper -c root list >/dev/null 2>&1; then
        (
            set -e
            umount /.snapshots 2>/dev/null || true
            rmdir /.snapshots 2>/dev/null || true
            if [[ ! -d /.snapshots ]]; then
                snapper --no-dbus -c root create-config /
                btrfs subvolume delete /.snapshots 2>/dev/null || true
                mkdir -p /.snapshots
                mount /.snapshots 2>/dev/null || mount -t btrfs -o rw,noatime,compress=zstd:1,subvol=@snapshots "$(findmnt -no SOURCE / | sed 's/\[.*//')" /.snapshots 2>/dev/null || true
                chmod 750 /.snapshots 2>/dev/null || true
            fi
        ) || log_warn "Snapper chroot pre-configuration skipped (can be initialized after first boot)."
        snap_cfg="/etc/snapper/configs/root"
        if [[ -f "${snap_cfg}" ]]; then
            sed -i 's/^ALLOW_GROUPS=.*/ALLOW_GROUPS="wheel"/' "${snap_cfg}"
            sed -i 's/^SYNC_ACL=.*/SYNC_ACL="yes"/' "${snap_cfg}"
            sed -i "s/^NUMBER_LIMIT=.*/NUMBER_LIMIT=\"${SNAPPER_NUMBER_LIMIT:-10}\"/" "${snap_cfg}"
            sed -i "s/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY=\"${SNAPPER_TIMELINE_LIMIT_HOURLY:-4}\"/" "${snap_cfg}"
            sed -i "s/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY=\"${SNAPPER_TIMELINE_LIMIT_DAILY:-4}\"/" "${snap_cfg}"
            sed -i "s/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY=\"${SNAPPER_TIMELINE_LIMIT_WEEKLY:-2}\"/" "${snap_cfg}"
            sed -i "s/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY=\"${SNAPPER_TIMELINE_LIMIT_MONTHLY:-1}\"/" "${snap_cfg}"
            sed -i "s/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY=\"${SNAPPER_TIMELINE_LIMIT_YEARLY:-0}\"/" "${snap_cfg}"
            snapper --no-dbus -c root create -t single -d "factory-baseline" || true
        fi
        systemctl enable snapper-timeline.timer snapper-cleanup.timer || true
        if [[ "${BOOT_STRATEGY}" == "grub" ]]; then
            systemctl enable grub-btrfsd.service || true
            grub-mkconfig -o /boot/grub/grub.cfg || true
        fi
    fi
elif [[ "${AUTO_RUN_STAGE2:-true}" == "true" ]]; then
    touch "${USER_HOME}/.arch-setup-pending"
    cat > "${USER_HOME}/.bash_profile" <<'EOF'
# ~/.bash_profile
[[ -f ~/.bashrc ]] && . ~/.bashrc

if [[ -f ~/.arch-setup-pending && -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    echo ""
    echo "==> First-boot Arkyon desktop setup is pending."
    echo "==> Launching ~/ArchLinuxSetup/post-install.sh..."
    sleep 2
    if ~/ArchLinuxSetup/post-install.sh; then
        rm -f ~/.arch-setup-pending
    else
        echo "Stage 2 setup exited with an error. Re-run: ~/ArchLinuxSetup/post-install.sh"
    fi
fi
EOF
fi

# Ensure no background user gvfs/dbus helpers keep /mnt busy on unmount
pkill -u "${USERNAME}" 2>/dev/null || true
umount -l "${USER_HOME}/.gvfs" 2>/dev/null || true
chown -R "${USERNAME}:${USERNAME}" "${TARGET_REPO}"
find "${USER_HOME}" -xdev -path "${USER_HOME}/.gvfs" -prune -o -exec chown -h "${USERNAME}:${USERNAME}" {} +
log_ok "Chroot configuration completed."
