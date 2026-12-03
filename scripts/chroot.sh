#!/usr/bin/env bash
# Runs inside arch-chroot during Stage 1.
# Configures locale, timezone, hostname, users, initramfs, GRUB, and Stage 2 handoff.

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
echo "KEYMAP=${KEYMAP}" > /etc/vconsole.conf

log_section "Configuring hostname and hosts"
echo "${HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${HOSTNAME}.localdomain ${HOSTNAME}
EOF

log_section "Creating user '${USERNAME}' and configuring sudo"
if ! id -u "${USERNAME}" >/dev/null 2>&1; then
    useradd -m -G wheel,video,input,audio -s /bin/bash "${USERNAME}"
fi
printf '%s:%s\n' "${USERNAME}" "${USER_PASSWORD}" | chpasswd
printf 'root:%s\n' "${USER_PASSWORD}" | chpasswd

cat > /etc/sudoers.d/10-wheel <<'EOF'
%wheel ALL=(ALL:ALL) ALL
EOF
chmod 0440 /etc/sudoers.d/10-wheel

log_section "Building initramfs and installing GRUB bootloader"
if ! grep -q '^BINARIES=.*btrfs' /etc/mkinitcpio.conf; then
    sed -i 's/^BINARIES=(\(.*\))/BINARIES=(\1 btrfs)/' /etc/mkinitcpio.conf
    sed -i 's/^BINARIES=( /BINARIES=(/' /etc/mkinitcpio.conf
fi
mkinitcpio -P

if [[ "${CPU_VENDOR:-}" == "amd" ]]; then
    if ! grep -q 'amd_pstate=active' /etc/default/grub; then
        sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 amd_pstate=active"/' /etc/default/grub
    fi
fi

grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=GRUB
grub-mkconfig -o /boot/grub/grub.cfg

log_section "Enabling essential Stage 1 services"
systemctl enable NetworkManager.service

log_section "Staging ArchLinuxSetup for user '${USERNAME}'"
USER_HOME="/home/${USERNAME}"
TARGET_REPO="${USER_HOME}/ArchLinuxSetup"
rm -rf "${TARGET_REPO}"
cp -a "${REPO_SRC}" "${TARGET_REPO}"
chmod +x "${TARGET_REPO}/install.sh" "${TARGET_REPO}/post-install.sh" "${TARGET_REPO}"/scripts/*.sh

if [[ "${AUTO_RUN_STAGE2:-true}" == "true" ]]; then
    touch "${USER_HOME}/.arch-setup-pending"
    cat > "${USER_HOME}/.bash_profile" <<'EOF'
# ~/.bash_profile
[[ -f ~/.bashrc ]] && . ~/.bashrc

if [[ -f ~/.arch-setup-pending && -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    echo ""
    echo "==> First-boot Arch Linux desktop setup is pending."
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

chown -R "${USERNAME}:${USERNAME}" "${TARGET_REPO}" "${USER_HOME}"
log_ok "Chroot configuration completed."
