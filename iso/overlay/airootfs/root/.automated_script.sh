#!/usr/bin/env bash
# Live ISO entry point on tty1: mirrors Omarchy's VT setup (Tokyo Night
# console palette, patched Terminus font, dynamic terminal sizing, and
# clean stdout-log / stderr-TUI split so gum renders crisply on tty1).
set -euo pipefail

[[ "$(tty 2>/dev/null || true)" == "/dev/tty1" ]] || exit 0
[[ -f /run/arkyon-installer-started ]] && exit 0
touch /run/arkyon-installer-started

export ARKYON_PATH="/root/ArchLinuxSetup"
export ARKYON_INSTALL_LOG_FILE="/var/log/arkyon-install.log"
export GUM_CHOOSE_SHOW_HELP=false
export GUM_CONFIRM_SHOW_HELP=false
export GUM_FILTER_SHOW_HELP=false
export GUM_INPUT_SHOW_HELP=false
export CLICOLOR_FORCE=1
export FORCE_COLOR=1

# Wait briefly for DRM/KMS framebuffer geometry to settle before picking font size
for _ in {1..15}; do
    cols="$(stty size 2>/dev/null </dev/tty | awk '{print $2}' || echo 80)"
    [[ "${cols:-80}" -gt 80 ]] && break
    sleep 0.2
done

# Apply patched Terminus PSF font sized to framebuffer width
apply_console_font() {
    local fb_w=0 src_font="/usr/share/kbd/consolefonts/ter-v16n.psf.gz"
    if [[ -r /sys/class/graphics/fb0/virtual_size ]]; then
        fb_w="$(cut -d, -f1 /sys/class/graphics/fb0/virtual_size 2>/dev/null || echo 0)"
    fi
    if [[ "${fb_w:-0}" -ge 1920 && -f /usr/share/kbd/consolefonts/ter-v24n.psf.gz ]]; then
        src_font="/usr/share/kbd/consolefonts/ter-v24n.psf.gz"
    elif [[ -f /usr/share/kbd/consolefonts/ter-v16n.psf.gz ]]; then
        src_font="/usr/share/kbd/consolefonts/ter-v16n.psf.gz"
    fi
    if [[ -f "${src_font}" && -f /usr/local/bin/arkyon-console-font ]]; then
        python3 /usr/local/bin/arkyon-console-font "${src_font}" /tmp/arkyon-console.psf 2>/dev/null && \
            setfont /tmp/arkyon-console.psf -C /dev/tty1 2>/dev/null || true
    else
        setfont ter-v16n -C /dev/tty1 2>/dev/null || true
    fi
}
apply_console_font

# Apply Tokyo Night 16-color palette to the Linux VT (matching Omarchy ISO)
set_tokyo_night_colors() {
    printf '\e]P01a1b26\e]P1f7768e\e]P29ece6a\e]P3e0af68' >/dev/tty
    printf '\e]P47aa2f7\e]P5bb9af7\e]P67dcfff\e]P7a9b1d6' >/dev/tty
    printf '\e]P8414868\e]P9f7768e\e]PA9ece6a\e]PBe0af68' >/dev/tty
    printf '\e]PC7aa2f7\e]PDbb9af7\e]PE7dcfff\e]PFc0caf5' >/dev/tty
    printf '\033[0m' >/dev/tty
    clear >/dev/tty
}
set_tokyo_night_colors

mkdir -p /var/log
touch "${ARKYON_INSTALL_LOG_FILE}"

COLUMNS="$(stty size 2>/dev/null </dev/tty | awk '{print $2}' || echo 80)"
LINES="$(stty size 2>/dev/null </dev/tty | awk '{print $1}' || echo 24)"
export COLUMNS LINES

exec > >(tee >(sed -u 's/\x1b\[[0-9;?]*[A-Za-z]//g' >>"${ARKYON_INSTALL_LOG_FILE}") 2>/dev/null) 2>/dev/tty

cd "${ARKYON_PATH}"
if ! "${ARKYON_PATH}/install.sh"; then
    echo ""
    echo "Arkyon installer exited with an error. Inspect ${ARKYON_INSTALL_LOG_FILE} or re-run: ${ARKYON_PATH}/install.sh"
fi
