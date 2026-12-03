#!/usr/bin/env bash
# Turnkey VM & ISO test setup for Arkyon:
# 1. Installs archiso, squashfs-tools, qemu-desktop, edk2-ovmf, gum, shellcheck
# 2. Builds the pre-baked single-stage Arkyon ISO (iso/out/arkyon-*.iso)
# 3. Initializes a 40G QEMU virtual disk + writable UEFI NVRAM and offers to boot it

set -euo pipefail

ISO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${ISO_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${REPO_ROOT}/scripts/lib.sh"

SKIP_BUILD="false"
AUTO_LAUNCH="true"
for arg in "$@"; do
    case "${arg}" in
        --no-build) SKIP_BUILD="true" ;;
        --no-launch) AUTO_LAUNCH="false" ;;
        -h|--help)
            cat <<'EOF'
Usage: ./iso/setup-vm.sh [--no-build] [--no-launch]
  --no-build   Install VM/ISO packages and prepare disk without building the ISO yet
  --no-launch  Build ISO and prepare VM disk without launching QEMU immediately
EOF
            exit 0
            ;;
        *) die "Unknown option: ${arg}" ;;
    esac
done

log_section "1/3 Installing required ISO builder & QEMU VM packages"
sudo pacman -S --needed --noconfirm \
    archiso \
    arch-install-scripts \
    squashfs-tools \
    qemu-desktop \
    edk2-ovmf \
    gum \
    shellcheck

if [[ "${SKIP_BUILD}" != "true" ]]; then
    log_section "2/3 Building pre-baked Arkyon ISO (requires root)"
    sudo "${ISO_DIR}/build-iso.sh"
else
    log_info "2/3 Skipping ISO build (--no-build)."
fi

log_section "3/3 Preparing 40G QCOW2 disk & UEFI NVRAM"
mkdir -p "${ISO_DIR}/vm"
if [[ ! -f "${ISO_DIR}/vm/test-disk.qcow2" ]]; then
    qemu-img create -f qcow2 "${ISO_DIR}/vm/test-disk.qcow2" 40G
fi

for v in /usr/share/edk2/x64/OVMF_VARS.4m.fd /usr/share/edk2/x64/OVMF_VARS.fd /usr/share/OVMF/OVMF_VARS.fd; do
    if [[ -f "${v}" && ! -f "${ISO_DIR}/vm/OVMF_VARS.fd" ]]; then
        cp -f "${v}" "${ISO_DIR}/vm/OVMF_VARS.fd"
        break
    fi
done

log_ok "VM environment ready!"
echo
echo "Useful commands:"
echo "  ./iso/test-iso.sh          # Boot the Arkyon ISO to test installation onto /dev/vda"
echo "  ./iso/test-iso.sh --disk   # Boot your newly installed Arkyon system from disk"
echo "  ./iso/test-iso.sh --reset  # Wipe VM disk for a fresh install test"
echo

if [[ "${AUTO_LAUNCH}" == "true" && "${SKIP_BUILD}" != "true" ]]; then
    exec "${ISO_DIR}/test-iso.sh"
fi
