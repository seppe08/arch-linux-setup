#!/usr/bin/env bash
# Launch a UEFI QEMU/KVM VM to test the Arkyon ISO or installed virtual disk.
#
# Usage:
#   ./iso/test-iso.sh                 Boot latest Arkyon ISO from iso/out/
#   ./iso/test-iso.sh --disk          Boot directly from installed VM disk (no ISO)
#   ./iso/test-iso.sh --reset         Recreate fresh 40G disk + UEFI NVRAM before booting ISO
#   ./iso/test-iso.sh --gtk           Use GTK display instead of SDL (zoom-to-fit disabled)
#   ./iso/test-iso.sh --serial        Log VM serial output to iso/vm/console.log
#   ./iso/test-iso.sh --iso <path>    Boot a specific ISO file

set -euo pipefail

ISO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${ISO_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${REPO_ROOT}/scripts/lib.sh"

MODE="iso"
CUSTOM_ISO=""
RESET_DISK="false"
DISPLAY_BACKEND="${VM_DISPLAY:-sdl}"
LOG_SERIAL="false"
VM_RAM_MB="${VM_RAM_MB:-4096}"
VM_CPUS="${VM_CPUS:-4}"
VM_XRES="${VM_XRES:-1280}"
VM_YRES="${VM_YRES:-720}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --disk)
            MODE="disk"
            shift
            ;;
        --reset)
            RESET_DISK="true"
            shift
            ;;
        --gtk)
            DISPLAY_BACKEND="gtk"
            shift
            ;;
        --serial)
            LOG_SERIAL="true"
            shift
            ;;
        --iso)
            [[ $# -ge 2 ]] || die "--iso requires a path."
            CUSTOM_ISO="$2"
            shift 2
            ;;
        -h|--help)
            sed -n '2,11p' "$0"
            exit 0
            ;;
        *)
            die "Unknown option: $1"
            ;;
    esac
done

command -v qemu-system-x86_64 >/dev/null 2>&1 || die "qemu-system-x86_64 not installed (run: ./iso/setup-vm.sh)"
command -v qemu-img >/dev/null 2>&1 || die "qemu-img not installed (run: ./iso/setup-vm.sh)"

OVMF_CODE=""
OVMF_VARS_SRC=""
for pair in \
    "/usr/share/edk2/x64/OVMF_CODE.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd" \
    "/usr/share/edk2/x64/OVMF_CODE.fd:/usr/share/edk2/x64/OVMF_VARS.fd" \
    "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd"; do
    c="${pair%%:*}"
    v="${pair##*:}"
    if [[ -f "${c}" && -f "${v}" ]]; then
        OVMF_CODE="${c}"
        OVMF_VARS_SRC="${v}"
        break
    fi
done
[[ -n "${OVMF_CODE}" && -n "${OVMF_VARS_SRC}" ]] || die "OVMF UEFI firmware not found (install edk2-ovmf)."

mkdir -p "${ISO_DIR}/vm"
DISK_IMG="${ISO_DIR}/vm/test-disk.qcow2"
VARS_IMG="${ISO_DIR}/vm/OVMF_VARS.fd"

if [[ "${RESET_DISK}" == "true" ]]; then
    log_warn "Resetting VM disk (${DISK_IMG}) and UEFI NVRAM (${VARS_IMG})..."
    rm -f "${DISK_IMG}" "${VARS_IMG}"
fi

if [[ ! -f "${DISK_IMG}" ]]; then
    log_info "Creating 40G virtual disk at ${DISK_IMG}..."
    qemu-img create -f qcow2 "${DISK_IMG}" 40G
fi

if [[ ! -f "${VARS_IMG}" ]]; then
    cp -f "${OVMF_VARS_SRC}" "${VARS_IMG}"
fi

kvm_flag=()
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
    kvm_flag=(-enable-kvm -cpu host)
else
    log_warn "/dev/kvm not accessible; falling back to TCG software emulation (slower)."
    kvm_flag=(-cpu qemu64)
fi

cd_args=()
if [[ "${MODE}" == "iso" ]]; then
    if [[ -n "${CUSTOM_ISO}" ]]; then
        ISO_FILE="${CUSTOM_ISO}"
    else
        ISO_FILE="$(find "${ISO_DIR}/out" -maxdepth 1 -type f -name '*.iso' 2>/dev/null | sort | tail -n1 || true)"
    fi
    [[ -n "${ISO_FILE}" && -f "${ISO_FILE}" ]] || die "No .iso found in ${ISO_DIR}/out. Build one first with: sudo ./iso/build-iso.sh"
    cd_args=(-cdrom "${ISO_FILE}" -boot order=d)
    log_info "Launching Arkyon VM from ISO: ${ISO_FILE}"
else
    cd_args=(-boot order=c)
    log_info "Launching Arkyon VM from installed disk: ${DISK_IMG}"
fi

display_args=(-display "sdl,gl=on")
if [[ "${DISPLAY_BACKEND}" == "gtk" ]]; then
    display_args=(-display "gtk,gl=on,zoom-to-fit=off,show-menubar=off")
fi

serial_args=()
if [[ "${LOG_SERIAL}" == "true" ]]; then
    serial_args=(-serial "file:${ISO_DIR}/vm/console.log")
    log_info "Logging VM serial output to ${ISO_DIR}/vm/console.log"
fi

exec qemu-system-x86_64 \
    "${kvm_flag[@]}" \
    -machine q35 \
    -m "${VM_RAM_MB}" \
    -smp "${VM_CPUS}" \
    -drive "if=pflash,format=raw,readonly=on,file=${OVMF_CODE}" \
    -drive "if=pflash,format=raw,file=${VARS_IMG}" \
    -drive "file=${DISK_IMG},if=virtio,format=qcow2" \
    "${cd_args[@]}" \
    -nic user,model=virtio-net-pci \
    -device "virtio-vga-gl,xres=${VM_XRES},yres=${VM_YRES}" \
    "${display_args[@]}" \
    "${serial_args[@]}" \
    -usb -device usb-tablet
