#!/usr/bin/env bash
# Stage 2: Post-Install Desktop, Hardware, Safety & Dotfiles Setup
# Run as your normal user (NOT root) after rebooting into the new Arch system.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/scripts/lib.sh"
# shellcheck source=scripts/tui.sh
source "${SCRIPT_DIR}/scripts/tui.sh"

LOG_FILE="${SCRIPT_DIR}/install-stage2.log"
exec > >(tee -a "${LOG_FILE}") 2>&1

ensure_non_root_with_sudo() {
    [[ "${EUID}" -ne 0 ]] || die "Do not run post-install.sh as root. Run it as your regular user; it will invoke sudo when needed."
    command -v sudo >/dev/null 2>&1 || die "sudo is required."
    log_info "Authenticating sudo for Stage 2 setup..."
    sudo -v

    # Keep sudo credential cache alive until this script finishes
    (
        while kill -0 "$$" 2>/dev/null; do
            sudo -n true 2>/dev/null || exit 0
            sleep 50
        done
    ) &
    SUDO_KEEPALIVE_PID=$!
    trap 'kill "${SUDO_KEEPALIVE_PID}" 2>/dev/null || true' EXIT
}

ensure_network() {
    log_section "Checking network connectivity"
    if curl -fsI --max-time 5 https://archlinux.org >/dev/null 2>&1; then
        log_ok "Internet connection is active."
        return 0
    fi

    log_warn "No internet connection detected."
    if command -v nmtui >/dev/null 2>&1; then
        log_info "Opening NetworkManager TUI (nmtui) so you can connect to Wi-Fi..."
        nmtui || true
    fi

    curl -fsI --max-time 5 https://archlinux.org >/dev/null 2>&1 || \
        die "Still offline. Connect to Wi-Fi (nmcli device wifi connect <SSID> --ask) and re-run post-install.sh."
    log_ok "Internet connection verified."
}

run_module() {
    local module_path="$1"
    [[ -f "${module_path}" ]] || die "Module not found: ${module_path}"
    log_section "Running $(basename "${module_path}")"
    # Export REPO_DIR so modules know where config.env, themes/, and dotfiles/ live
    REPO_DIR="${SCRIPT_DIR}" bash "${module_path}"
}

main() {
    tui_init_console
    load_config "${SCRIPT_DIR}"
    tui_banner "${SCRIPT_DIR}" "Arkyon  •  Stage 2 Desktop & Hardware Provisioning"
    ensure_non_root_with_sudo
    ensure_network

    local -a modules=(
        "${SCRIPT_DIR}/scripts/01-system.sh"
        "${SCRIPT_DIR}/scripts/02-hardware.sh"
        "${SCRIPT_DIR}/scripts/03-desktop.sh"
        "${SCRIPT_DIR}/scripts/04-dotfiles.sh"
        "${SCRIPT_DIR}/scripts/05-optional.sh"
    )

    if [[ $# -gt 0 ]]; then
        local target idx=1 total=$#
        for target in "$@"; do
            tui_progress_bar "${idx}" "${total}" "Module: ${target}"
            run_module "${SCRIPT_DIR}/scripts/${target}"
            ((idx++))
        done
    else
        local mod idx=1 total=${#modules[@]}
        for mod in "${modules[@]}"; do
            tui_progress_bar "${idx}" "${total}" "Module: $(basename "${mod}")"
            run_module "${mod}"
            ((idx++))
        done
    fi

    rm -f "${HOME}/.arch-setup-pending"
    tui_summary_card "Arkyon Stage 2 Complete!" \
        "Arkyon (Arch + Hyprland + Quickshell) is ready." \
        "Theme applied : ${THEME_PRESET:-tokyo-night} (change anytime via 'arkyon-theme-set' or Super+Ctrl+T)" \
        "Quick menu    : Run 'arkyon-menu' or press Super+Space" \
        "Next step     : sudo reboot"
}

main "$@"
