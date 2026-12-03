#!/usr/bin/env bash
# Build a bootable Arkyon ISO with a pre-baked offline SquashFS root image (arkyon-root.sfs).
# Models Omarchy 4.5.0's live ISO boot flow using 100% official Arch Linux packages.
# Must be run on an Arch Linux host with 'archiso', 'arch-install-scripts', and 'squashfs-tools'.

set -euo pipefail

ISO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${ISO_DIR}/.." && pwd)"
RELENG_SRC="/usr/share/archiso/configs/releng"
BUILD_PROFILE="${ISO_DIR}/work/profile"
ROOTFS_DIR="${ISO_DIR}/work/rootfs"
WORK_DIR="${ISO_DIR}/work/mkarchiso"
OUT_DIR="${ISO_DIR}/out"

# shellcheck source=scripts/lib.sh
source "${REPO_ROOT}/scripts/lib.sh"

[[ "${EUID}" -eq 0 ]] || die "Run iso/build-iso.sh as root (sudo ./iso/build-iso.sh)."
for tool in mkarchiso pacstrap arch-chroot mksquashfs; do
    command -v "${tool}" >/dev/null 2>&1 || die "'${tool}' not found. Install: sudo pacman -S archiso arch-install-scripts squashfs-tools"
done
[[ -d "${RELENG_SRC}" ]] || die "Archiso releng template not found at ${RELENG_SRC}."

build_prebaked_rootfs() {
    log_section "Building pre-baked Arkyon root filesystem (${ROOTFS_DIR})"
    rm -rf "${ROOTFS_DIR}"
    mkdir -p "${ROOTFS_DIR}"

    local -a root_pkgs=(
        base base-devel linux linux-headers linux-firmware amd-ucode intel-ucode
        btrfs-progs cryptsetup dosfstools exfatprogs efibootmgr limine grub grub-btrfs plymouth
        snapper snap-pac inotify-tools networkmanager iwd zram-generator
        sudo git neovim python bash-completion reflector gum jq socat
        pacman-contrib ufw earlyoom
        mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon
        vulkan-intel lib32-vulkan-intel intel-media-driver libva-utils
        pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber pamixer playerctl
        power-profiles-daemon acpi upower brightnessctl udiskie
        bluez bluez-utils blueman network-manager-applet cups cups-filters system-config-printer
        sddm uwsm hyprland hyprpolkitagent hyprland-guiutils xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
        quickshell qt6-base qt6-declarative qt6-multimedia qt6-svg qt6-wayland qt6-imageformats
        hyprlock hypridle hyprsunset hyprpicker
        libnotify wl-clipboard cliphist grim slurp ffmpeg imagemagick
        tesseract tesseract-data-eng zbar
        alacritty foot btop chromium nautilus gvfs gvfs-smb gvfs-mtp evince imv mpv
        xdg-terminal-exec xdg-user-dirs gnome-keyring libsecret
        ripgrep fd fzf eza bat starship lazygit tmux fastfetch
        noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-jetbrains-mono-nerd
        otf-geist-mono-nerd ttf-nerd-fonts-symbols ttf-nerd-fonts-symbols-mono
        woff2-font-awesome adw-gtk-theme gnome-themes-extra papirus-icon-theme qt5ct qt6ct
        docker docker-compose docker-buildx
    )

    configure_pacman_conf /etc/pacman.conf
    pacstrap -c -K "${ROOTFS_DIR}" "${root_pkgs[@]}"
    configure_pacman_conf "${ROOTFS_DIR}/etc/pacman.conf"

    # Stage full Arkyon system tree (/usr/share/arkyon + /usr/local/bin)
    mkdir -p \
        "${ROOTFS_DIR}/usr/share/arkyon" \
        "${ROOTFS_DIR}/usr/local/bin" \
        "${ROOTFS_DIR}/usr/share/wayland-sessions" \
        "${ROOTFS_DIR}/usr/share/plymouth/themes/arkyon" \
        "${ROOTFS_DIR}/usr/share/sddm/themes/arkyon" \
        "${ROOTFS_DIR}/etc/sddm.conf.d" \
        "${ROOTFS_DIR}/etc/skel/.config"

    cp -a "${REPO_ROOT}/dotfiles/arkyon-shell" "${ROOTFS_DIR}/usr/share/arkyon/shell"
    cp -a "${REPO_ROOT}/dotfiles/arkyon-default" "${ROOTFS_DIR}/usr/share/arkyon/default"
    cp -a "${REPO_ROOT}/dotfiles/arkyon-applications" "${ROOTFS_DIR}/usr/share/arkyon/applications"
    cp -a "${REPO_ROOT}/themes" "${ROOTFS_DIR}/usr/share/arkyon/themes"
    cp -a "${REPO_ROOT}/assets/." "${ROOTFS_DIR}/usr/share/arkyon/"
    cp -a "${REPO_ROOT}/bin/"* "${ROOTFS_DIR}/usr/local/bin/"
    chmod 0755 "${ROOTFS_DIR}/usr/local/bin/"*
    ln -sfn /usr/local/bin "${ROOTFS_DIR}/usr/share/arkyon/bin"

    cp -a "${REPO_ROOT}/dotfiles/agent/arch-health-agent.py" "${ROOTFS_DIR}/usr/local/bin/arch-health-agent"
    chmod 0755 "${ROOTFS_DIR}/usr/local/bin/arch-health-agent"

    # Wayland session, Plymouth theme, SDDM theme & compositor wrapper
    cp -a "${REPO_ROOT}/dotfiles/arkyon-default/wayland-sessions/." "${ROOTFS_DIR}/usr/share/wayland-sessions/"
    cp -a "${REPO_ROOT}/dotfiles/arkyon-default/plymouth/." "${ROOTFS_DIR}/usr/share/plymouth/themes/arkyon/"
    cp -a "${REPO_ROOT}/dotfiles/arkyon-default/sddm/arkyon/." "${ROOTFS_DIR}/usr/share/sddm/themes/arkyon/"
    cp -f "${REPO_ROOT}/dotfiles/arkyon-default/sddm/hyprland.lua" "${ROOTFS_DIR}/usr/share/sddm/hyprland.lua"

    cat > "${ROOTFS_DIR}/etc/sddm.conf.d/10-wayland.conf" <<'EOF'
[General]
DisplayServer=wayland

[Wayland]
CompositorCommand=start-hyprland -- --config /usr/share/sddm/hyprland.lua
EOF
    cat > "${ROOTFS_DIR}/etc/sddm.conf.d/99-arkyon-login.conf" <<'EOF'
[Theme]
Current=arkyon

[Users]
RememberLastUser=true
RememberLastSession=true
EOF

    # Skeleton ~/.config defaults for new users
    cp -a "${REPO_ROOT}/dotfiles/hypr" "${ROOTFS_DIR}/etc/skel/.config/hypr"
    cp -a "${REPO_ROOT}/dotfiles/arkyon-config" "${ROOTFS_DIR}/etc/skel/.config/arkyon"
    for d in alacritty foot btop xdg-desktop-portal; do
        if [[ -d "${REPO_ROOT}/dotfiles/arkyon-default/${d}" ]]; then
            cp -a "${REPO_ROOT}/dotfiles/arkyon-default/${d}" "${ROOTFS_DIR}/etc/skel/.config/${d}"
        fi
    done
    cp -f "${REPO_ROOT}/dotfiles/bash/.bashrc" "${ROOTFS_DIR}/etc/skel/.bashrc"
    cp -f "${REPO_ROOT}/dotfiles/fontconfig/fonts.conf" "${ROOTFS_DIR}/etc/skel/.config/fontconfig/fonts.conf" 2>/dev/null || {
        mkdir -p "${ROOTFS_DIR}/etc/skel/.config/fontconfig"
        cp -f "${REPO_ROOT}/dotfiles/fontconfig/fonts.conf" "${ROOTFS_DIR}/etc/skel/.config/fontconfig/fonts.conf"
    }

    # Stage system defaults (zram, sysctl, logind, docker, release)
    mkdir -p "${ROOTFS_DIR}/etc/systemd/logind.conf.d" "${ROOTFS_DIR}/etc/sysctl.d" "${ROOTFS_DIR}/etc/docker"
    cat > "${ROOTFS_DIR}/etc/sysctl.d/99-zram.conf" <<'EOF'
vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
EOF
    cat > "${ROOTFS_DIR}/etc/systemd/logind.conf.d/10-laptop.conf" <<'EOF'
[Login]
HandlePowerKey=ignore
HandleLidSwitch=suspend
HandleLidSwitchDocked=ignore
EOF
    cat > "${ROOTFS_DIR}/etc/docker/daemon.json" <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF
    cat > "${ROOTFS_DIR}/etc/arkyon-release" <<'EOF'
Arkyon Linux (Arch + Hyprland + Quickshell)
EOF
    cat > "${ROOTFS_DIR}/etc/issue" <<'EOF'
Arkyon \r (\l)

EOF

    # Enable system & global audio services in the pre-baked rootfs
    arch-chroot "${ROOTFS_DIR}" /bin/bash -c '
        set -euo pipefail
        systemctl enable \
            NetworkManager.service \
            sddm.service \
            systemd-timesyncd.service \
            earlyoom.service \
            fstrim.timer \
            paccache.timer \
            reflector.timer \
            power-profiles-daemon.service \
            bluetooth.service \
            cups.service \
            docker.service \
            ufw.service
        systemctl --global enable \
            pipewire.socket \
            pipewire-pulse.socket \
            wireplumber.service
        ufw default deny incoming || true
        ufw default allow outgoing || true
        ufw --force enable || true
        rm -rf /var/cache/pacman/pkg/*
    '
}

log_section "Preparing custom archiso profile from releng"
rm -rf "${BUILD_PROFILE}" "${WORK_DIR}"
mkdir -p "${BUILD_PROFILE}" "${OUT_DIR}"
cp -a "${RELENG_SRC}/." "${BUILD_PROFILE}/"

# Live ISO packages for single-stage offline install + clean VT console (no kmscon)
extra_pkgs=(
    gum
    jq
    squashfs-tools
    terminus-font
    btrfs-progs
    cryptsetup
    limine
    plymouth
    python
    git
    reflector
    networkmanager
    parted
    gptfdisk
)
for pkg in "${extra_pkgs[@]}"; do
    if ! grep -qx "${pkg}" "${BUILD_PROFILE}/packages.x86_64"; then
        echo "${pkg}" >> "${BUILD_PROFILE}/packages.x86_64"
    fi
done

build_prebaked_rootfs

# Compress pre-baked rootfs into ISO
mkdir -p "${BUILD_PROFILE}/airootfs/usr/share/arkyon-iso"
log_section "Compressing rootfs -> arkyon-root.sfs (zstd)"
mksquashfs "${ROOTFS_DIR}" "${BUILD_PROFILE}/airootfs/usr/share/arkyon-iso/arkyon-root.sfs" \
    -comp zstd -Xcompression-level 12 -noappend
rm -rf "${ROOTFS_DIR}"

# Stage Arkyon setup repo inside live ISO /root/ArchLinuxSetup
TARGET_STAGE="${BUILD_PROFILE}/airootfs/root/ArchLinuxSetup"
mkdir -p "${TARGET_STAGE}"
tar -C "${REPO_ROOT}" \
    --exclude='./.git' \
    --exclude='./iso/work' \
    --exclude='./iso/out' \
    --exclude='./iso/vm' \
    --exclude='./install-stage1.log' \
    --exclude='./install-stage2.log' \
    -cf - . | tar -C "${TARGET_STAGE}" -xf -

# Console font patcher & fast silent tty1 autologin (mirrors Omarchy's getty@tty1 drop-ins)
mkdir -p "${BUILD_PROFILE}/airootfs/usr/local/bin" \
         "${BUILD_PROFILE}/airootfs/etc/systemd/system/getty@tty1.service.d"
cp -f "${ISO_DIR}/console-font.py" "${BUILD_PROFILE}/airootfs/usr/local/bin/arkyon-console-font"
chmod 0755 "${BUILD_PROFILE}/airootfs/usr/local/bin/arkyon-console-font"

cat > "${BUILD_PROFILE}/airootfs/etc/systemd/system/getty@tty1.service.d/10-type-simple.conf" <<'EOF'
[Service]
Type=simple
EOF
cat > "${BUILD_PROFILE}/airootfs/etc/systemd/system/getty@tty1.service.d/arkyon-no-idle.conf" <<'EOF'
[Service]
Type=simple
ExecStartPre=-/usr/bin/busctl --timeout=2 call org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager SetShowStatus s no
ExecStopPost=-/usr/bin/busctl --timeout=2 call org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager SetShowStatus s ""
EOF

rm -f "${BUILD_PROFILE}/airootfs/root/.zprofile"
cp -f "${ISO_DIR}/overlay/airootfs/root/.automated_script.sh" "${BUILD_PROFILE}/airootfs/root/.automated_script.sh"
chmod 0755 "${BUILD_PROFILE}/airootfs/root/.automated_script.sh"
echo "FONT=ter-v16n" > "${BUILD_PROFILE}/airootfs/etc/vconsole.conf"

# Fast silent boot into Arkyon installer (matches Omarchy GRUB/efiboot config)
if [[ -f "${BUILD_PROFILE}/grub/grub.cfg" ]]; then
    sed -i 's/^timeout=.*/timeout=0/' "${BUILD_PROFILE}/grub/grub.cfg"
    sed -i 's/^timeout_style=.*/timeout_style=hidden/' "${BUILD_PROFILE}/grub/grub.cfg"
    sed -i 's/Arch Linux/Arkyon/g' "${BUILD_PROFILE}/grub/grub.cfg"
fi
if [[ -f "${BUILD_PROFILE}/efiboot/loader/loader.conf" ]]; then
    sed -i 's/^timeout .*/timeout 0/' "${BUILD_PROFILE}/efiboot/loader/loader.conf"
fi
if [[ -f "${BUILD_PROFILE}/syslinux/syslinux.cfg" ]]; then
    sed -i 's/^TIMEOUT .*/TIMEOUT 5/' "${BUILD_PROFILE}/syslinux/syslinux.cfg"
fi

# Blank personal identity/disk defaults inside the ISO so the installer always asks fresh
sed -i 's/^HOSTNAME=.*/HOSTNAME=""/' "${TARGET_STAGE}/config.env"
sed -i 's/^USERNAME=.*/USERNAME=""/' "${TARGET_STAGE}/config.env"
sed -i 's/^KEYMAP=.*/KEYMAP=""/' "${TARGET_STAGE}/config.env"
sed -i 's/^TIMEZONE=.*/TIMEZONE=""/' "${TARGET_STAGE}/config.env"
sed -i 's/^TARGET_DISK=.*/TARGET_DISK=""/' "${TARGET_STAGE}/config.env"

# Customize ISO identity in profiledef.sh
sed -i 's/^iso_name=.*/iso_name="arkyon"/' "${BUILD_PROFILE}/profiledef.sh"
# shellcheck disable=SC2016
sed -i 's/^iso_label=.*/iso_label="ARKYON_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"/' "${BUILD_PROFILE}/profiledef.sh"
sed -i 's|^file_permissions=(|file_permissions=(\n  ["/root/.automated_script.sh"]="0:0:755"\n  ["/usr/local/bin/arkyon-console-font"]="0:0:755"\n  ["/root/ArchLinuxSetup/install.sh"]="0:0:755"\n  ["/root/ArchLinuxSetup/post-install.sh"]="0:0:755"|' "${BUILD_PROFILE}/profiledef.sh"

log_section "Building ISO with mkarchiso -> ${OUT_DIR}"
mkarchiso -v -w "${WORK_DIR}" -o "${OUT_DIR}" "${BUILD_PROFILE}"
if [[ -n "${SUDO_USER:-}" ]]; then
    chown -R "${SUDO_USER}:${SUDO_USER}" "${OUT_DIR}" || true
fi
log_ok "Arkyon ISO build complete! Output directory: ${OUT_DIR}"
