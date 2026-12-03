#!/usr/bin/env bash
# Shared logging, package, and service helpers for Stage 1 & Stage 2 scripts.

if [[ -t 1 ]]; then
    readonly C_RESET=$'\033[0m'
    readonly C_BOLD=$'\033[1m'
    readonly C_BLUE=$'\033[1;34m'
    readonly C_GREEN=$'\033[1;32m'
    readonly C_YELLOW=$'\033[1;33m'
    readonly C_RED=$'\033[1;31m'
else
    readonly C_RESET="" C_BOLD="" C_BLUE="" C_GREEN="" C_YELLOW="" C_RED=""
fi

log_info()    { printf '%s[INFO]%s %s\n' "${C_BLUE}" "${C_RESET}" "$*"; }
log_ok()      { printf '%s[ OK ]%s %s\n' "${C_GREEN}" "${C_RESET}" "$*"; }
log_warn()    { printf '%s[WARN]%s %s\n' "${C_YELLOW}" "${C_RESET}" "$*" >&2; }
log_error()   { printf '%s[ERR ]%s %s\n' "${C_RED}" "${C_RESET}" "$*" >&2; }
log_section() { printf '\n%s==> %s%s\n' "${C_BOLD}${C_BLUE}" "$*" "${C_RESET}"; }

die() {
    log_error "$*"
    exit 1
}

# Load config.env relative to the repository root.
load_config() {
    local repo_dir="$1"
    local cfg="${repo_dir}/config.env"
    [[ -f "${cfg}" ]] || die "Missing configuration file: ${cfg}"
    # shellcheck source=/dev/null
    source "${cfg}"
}

# Install official repository packages idempotently using pacman.
install_pacman_pkgs() {
    local -a pkgs=("$@")
    [[ ${#pkgs[@]} -eq 0 ]] && return 0
    log_info "Installing pacman packages: ${pkgs[*]}"
    sudo pacman -S --needed --noconfirm "${pkgs[@]}"
}

# Install AUR packages using paru if available.
install_aur_pkgs() {
    local -a pkgs=("$@")
    [[ ${#pkgs[@]} -eq 0 ]] && return 0
    command -v paru >/dev/null 2>&1 || die "paru is not installed; cannot install AUR packages: ${pkgs[*]}"
    log_info "Installing AUR packages: ${pkgs[*]}"
    paru -S --needed --noconfirm "${pkgs[@]}"
}

# Enable one or more systemd system units safely.
enable_system_services() {
    local svc
    for svc in "$@"; do
        log_info "Enabling system service: ${svc}"
        sudo systemctl enable "${svc}"
    done
}

# Enable one or more systemd system units immediately if systemd is active.
enable_now_system_services() {
    local svc
    for svc in "$@"; do
        log_info "Enabling and starting system service: ${svc}"
        sudo systemctl enable --now "${svc}"
    done
}

# Enable one or more systemd user units safely.
enable_user_services() {
    local svc
    for svc in "$@"; do
        log_info "Enabling user service: ${svc}"
        systemctl --user enable "${svc}"
    done
}

# Configure /etc/pacman.conf inside target root or live system.
configure_pacman_conf() {
    local conf_path="${1:-/etc/pacman.conf}"
    log_info "Tuning ${conf_path} (Color, ILoveCandy, ParallelDownloads, multilib)"

    sed -i 's/^#Color/Color/' "${conf_path}"
    if ! grep -q '^ILoveCandy' "${conf_path}"; then
        sed -i '/^Color/a ILoveCandy' "${conf_path}"
    fi
    sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 5/' "${conf_path}"
    sed -i 's/^ParallelDownloads = .*/ParallelDownloads = 5/' "${conf_path}"

    # Uncomment [multilib] and its following Include line
    sed -i '/^#\[multilib\]/,/^#Include = \/etc\/pacman\.d\/mirrorlist/ s/^#//' "${conf_path}"
}

# Deploy a file from source to destination, backing up any existing non-symlink file.
deploy_config_file() {
    local src="$1"
    local dst="$2"
    local mode="${3:-0644}"

    [[ -e "${src}" ]] || die "Source file not found: ${src}"
    mkdir -p "$(dirname "${dst}")"

    if [[ -f "${dst}" && ! -L "${dst}" ]]; then
        if cmp -s "${src}" "${dst}"; then
            chmod "${mode}" "${dst}"
            return 0
        fi
        local ts backup
        ts="$(date +%Y%m%d%H%M%S)"
        backup="${dst}.bak.${ts}"
        log_warn "Backing up existing ${dst} -> ${backup}"
        mv "${dst}" "${backup}"
    fi

    install -m "${mode}" "${src}" "${dst}"
}

# Detect CPU vendor ("amd", "intel", or "unknown").
detect_cpu_vendor() {
    if grep -qi 'AuthenticAMD' /proc/cpuinfo; then
        echo "amd"
    elif grep -qi 'GenuineIntel' /proc/cpuinfo; then
        echo "intel"
    else
        echo "unknown"
    fi
}

# Return the partition device path for a disk and partition number (handles nvme/mmcblk vs sd/vd).
partition_path() {
    local disk="$1"
    local num="$2"
    if [[ "${disk}" =~ [0-9]$ ]]; then
        echo "${disk}p${num}"
    else
        echo "${disk}${num}"
    fi
}
