#!/usr/bin/env bash
# Arkyon TUI & Dashboard helpers (Charmbracelet gum VT interface).

TUI_HAS_GUM=0
TUI_PADDING_LEFT=0
TUI_LOGO_WIDTH=65
TUI_LOGO_HEIGHT=8

tui_detect_gum() {
    if command -v gum >/dev/null 2>&1; then
        TUI_HAS_GUM=1
    else
        TUI_HAS_GUM=0
    fi
}

tui_init_console() {
    if [[ -t 1 ]] && [[ "$(tty 2>/dev/null || true)" == /dev/tty[0-9]* ]]; then
        printf '\e]P01a1b26\e]P1f7768e\e]P29ece6a\e]P3e0af68\e]P47aa2f7\e]P5bb9af7\e]P67dcfff\e]P7a9b1d6' >/dev/tty 2>/dev/null || true
        printf '\e]P8414868\e]P9f7768e\e]PA9ece6a\e]PBe0af68\e]PC7aa2f7\e]PDbb9af7\e]PE7dcfff\e]PFc0caf5\e[0m' >/dev/tty 2>/dev/null || true
    fi

    export GUM_CHOOSE_SHOW_HELP=false
    export GUM_CONFIRM_SHOW_HELP=false
    export GUM_FILTER_SHOW_HELP=false
    export GUM_INPUT_SHOW_HELP=false

    export GUM_INPUT_CURSOR_FOREGROUND="12"
    export GUM_INPUT_PROMPT_FOREGROUND="14"
    export GUM_CHOOSE_CURSOR_FOREGROUND="12"
    export GUM_CHOOSE_SELECTED_FOREGROUND="10"
    export GUM_CHOOSE_HEADER_FOREGROUND="14"
    export GUM_CONFIRM_PROMPT_FOREGROUND="6"
    export GUM_CONFIRM_SELECTED_FOREGROUND="0"
    export GUM_CONFIRM_SELECTED_BACKGROUND="2"
    export GUM_CONFIRM_UNSELECTED_FOREGROUND="7"
    export GUM_CONFIRM_UNSELECTED_BACKGROUND="0"
    export GUM_SPIN_SPINNER_FOREGROUND="10"

    tui_detect_gum
}

tui_ensure_gum() {
    tui_detect_gum
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        return 0
    fi
    if [[ "${EUID}" -eq 0 ]] && command -v pacman >/dev/null 2>&1; then
        pacman -Sy --noconfirm --needed gum >/dev/null 2>&1 || true
        tui_detect_gum
    fi
}

tui_measure_terminal() {
    local logo_file="$1"
    local term_width=80

    if [[ -t 0 || -t 1 ]]; then
        term_width="$(stty size 2>/dev/null </dev/tty | awk '{print $2}' || true)"
    fi
    [[ "${term_width}" =~ ^[0-9]+$ && "${term_width}" -gt 0 ]] || term_width="${COLUMNS:-80}"

    if [[ -f "${logo_file}" ]]; then
        TUI_LOGO_WIDTH="$(LC_ALL=C awk '{ gsub(/[\200-\277]/, ""); if (length > max) max = length } END { print max+0 }' "${logo_file}")"
        TUI_LOGO_HEIGHT="$(wc -l <"${logo_file}")"
    fi
    [[ "${TUI_LOGO_WIDTH}" -gt 0 ]] || TUI_LOGO_WIDTH=65
    [[ "${TUI_LOGO_HEIGHT}" -gt 0 ]] || TUI_LOGO_HEIGHT=8

    TUI_PADDING_LEFT=$(( (term_width - TUI_LOGO_WIDTH) / 2 ))
    (( TUI_PADDING_LEFT < 0 )) && TUI_PADDING_LEFT=0

    local pad="0 0 0 ${TUI_PADDING_LEFT}"
    export GUM_CHOOSE_PADDING="${pad}"
    export GUM_FILTER_PADDING="${pad}"
    export GUM_INPUT_PADDING="${pad}"
    export GUM_SPIN_PADDING="${pad}"
    export GUM_CONFIRM_PADDING="${pad}"
}

# Wait briefly on live VT so DRM/KMS widens tty1 before drawing the centered logo.
tui_wait_for_stable_terminal() {
    local logo_file="$1"
    tui_measure_terminal "${logo_file}"
    [[ -t 1 && -c /dev/tty ]] || return 0

    local width last="" stable=0 waited=0
    while (( waited < 4000 )); do
        width="$(stty size 2>/dev/null </dev/tty | awk '{print $2}' || echo 0)"
        [[ "${width}" =~ ^[0-9]+$ ]] || width=0
        if [[ "${width}" == "${last}" ]] && (( width >= TUI_LOGO_WIDTH )); then
            (( ++stable >= 2 )) && break
        else
            stable=0
        fi
        last="${width}"
        sleep 0.15
        (( waited += 150 ))
    done
    tui_measure_terminal "${logo_file}"
}

tui_greeter() {
    local repo_dir="$1"
    local logo_file="${repo_dir}/assets/logo.txt"
    [[ -t 0 && -t 1 ]] || return 0

    tui_wait_for_stable_terminal "${logo_file}"
    local rows cols content_h top logo_row tagline_row hint_row
    read -r rows cols < <(stty size 2>/dev/null </dev/tty || echo "24 80")
    [[ "${rows}" =~ ^[0-9]+$ && "${rows}" -gt 0 ]] || rows=24
    [[ "${cols}" =~ ^[0-9]+$ && "${cols}" -gt 0 ]] || cols=80

    content_h=$(( TUI_LOGO_HEIGHT + 4 ))
    top=$(( (rows - content_h) / 2 ))
    (( top < 1 )) && top=1
    logo_row=$(( top ))
    tagline_row=$(( top + TUI_LOGO_HEIGHT + 1 ))
    hint_row=$(( top + TUI_LOGO_HEIGHT + 3 ))

    local indent tagline="Clean, Minimal & Keyboard-Driven Arch Linux" hint="Press Return to Start Install"
    indent="$(printf '%*s' "${TUI_PADDING_LEFT}" "")"
    local tpad=$(( (cols - ${#tagline}) / 2 )) hpad=$(( (cols - ${#hint}) / 2 ))
    (( tpad < 0 )) && tpad=0
    (( hpad < 0 )) && hpad=0

    printf '\033[?25l\033[H\033[2J' >/dev/tty
    printf '\033[%d;1H' "${logo_row}" >/dev/tty
    if [[ -f "${logo_file}" ]]; then
        while IFS= read -r line; do
            printf '%s\033[1;32m%s\033[0m\n' "${indent}" "${line}" >/dev/tty
        done < "${logo_file}"
    fi
    printf '\033[%d;%dH%s' "${tagline_row}" "$((tpad + 1))" "${tagline}" >/dev/tty
    printf '\033[%d;%dH\033[2m%s\033[0m' "${hint_row}" "$((hpad + 1))" "${hint}" >/dev/tty

    IFS= read -r _ </dev/tty || true
    printf '\033[0m\033[H\033[2J\033[?25h' >/dev/tty
}

tui_banner() {
    local repo_dir="$1"
    local subtitle="${2:-Arkyon  •  Arch + Hyprland + Quickshell}"
    local logo_file="${repo_dir}/assets/logo.txt"

    tui_measure_terminal "${logo_file}"
    if [[ -t 1 ]]; then
        printf '\033[H\033[2J'
    fi

    local indent
    indent="$(printf '%*s' "${TUI_PADDING_LEFT}" "")"

    echo
    if [[ -f "${logo_file}" ]]; then
        while IFS= read -r line; do
            printf '%s%s%s%s\n' "${indent}" $'\033[1;32m' "${line}" $'\033[0m'
        done < "${logo_file}"
    else
        printf '%s%s=== Arkyon ===%s\n' "${indent}" $'\033[1;32m' $'\033[0m'
    fi
    printf '%s%s%s%s\n\n' "${indent}" $'\033[2;37m' "${subtitle}" $'\033[0m'
}

tui_input() {
    local prompt="$1"
    local default_val="${2:-}"
    local val=""
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        val="$(gum input --prompt "${prompt}: " --value "${default_val}" --placeholder "${default_val}" </dev/tty)"
        printf '%s' "${val:-${default_val}}"
    else
        if [[ -n "${default_val}" ]]; then
            read -rp "  ${prompt} [${default_val}]: " val </dev/tty
            printf '%s' "${val:-${default_val}}"
        else
            read -rp "  ${prompt}: " val </dev/tty
            printf '%s' "${val}"
        fi
    fi
}

tui_password() {
    local prompt="$1"
    local val=""
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        val="$(gum input --password --prompt "${prompt}: " </dev/tty)"
    else
        read -rsp "  ${prompt}: " val </dev/tty
        echo >&2
    fi
    printf '%s' "${val}"
}

tui_choose() {
    local header="$1"
    shift
    local -a options=("$@")
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        gum choose --height 12 --header "${header}" "${options[@]}" </dev/tty
        return $?
    fi

    echo "  ${header}" >&2
    local i=1 opt
    for opt in "${options[@]}"; do
        printf '    %2d) %s\n' "${i}" "${opt}" >&2
        ((i++))
    done
    local idx=""
    while true; do
        read -rp "  Select [1-${#options[@]}]: " idx </dev/tty
        if [[ "${idx}" =~ ^[0-9]+$ ]] && (( idx >= 1 && idx <= ${#options[@]} )); then
            printf '%s' "${options[$((idx - 1))]}"
            return 0
        fi
    done
}

tui_confirm() {
    local prompt="$1"
    local default_yes="${2:-false}"
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        if [[ "${default_yes}" == "true" ]]; then
            gum confirm --default=true "${prompt}" </dev/tty
        else
            gum confirm --default=false "${prompt}" </dev/tty
        fi
        return $?
    fi

    local suffix="[y/N]" ans=""
    [[ "${default_yes}" == "true" ]] && suffix="[Y/n]"
    read -rp "  ${prompt} ${suffix} " ans </dev/tty
    ans="${ans,,}"
    if [[ -z "${ans}" ]]; then
        [[ "${default_yes}" == "true" ]]
        return $?
    fi
    [[ "${ans}" == "y" || "${ans}" == "yes" ]]
}

tui_summary_card() {
    local title="$1"
    shift
    if [[ "${TUI_HAS_GUM}" -eq 1 ]]; then
        local body
        body="$(printf '%s\n' "$@")"
        gum style --border rounded --border-foreground 2 --padding "1 2" --margin "0 0 1 ${TUI_PADDING_LEFT}" \
            "$(printf '\033[1;32m%s\033[0m\n\n%s' "${title}" "${body}")"
        return 0
    fi

    local indent
    indent="$(printf '%*s' "${TUI_PADDING_LEFT}" "")"
    printf '\n%s\033[1;32m┌─ %s\033[0m\n' "${indent}" "${title}"
    local line
    for line in "$@"; do
        printf '%s\033[1;32m│\033[0m %s\n' "${indent}" "${line}"
    done
    printf '%s\033[1;32m└────────────────────────────────────────────────────\033[0m\n\n' "${indent}"
}

tui_progress_bar() {
    local step="$1"
    local total="$2"
    local label="$3"
    local indent
    indent="$(printf '%*s' "${TUI_PADDING_LEFT}" "")"

    local width=$(( TUI_LOGO_WIDTH - 14 ))
    (( width < 24 )) && width=24
    local filled=$(( step * width / total ))
    local empty=$(( width - filled ))
    local pct=$(( step * 100 / total ))

    local bar_fill="" bar_empty=""
    (( filled > 0 )) && bar_fill="$(printf '█%.0s' $(seq 1 "${filled}"))"
    (( empty > 0 )) && bar_empty="$(printf '░%.0s' $(seq 1 "${empty}"))"

    printf '\n%s%s%s%s%s %3d%%\n' \
        "${indent}" $'\033[1;32m' "${bar_fill}" $'\033[2;37m' "${bar_empty}" "${pct}"
    printf '%s\033[1;37m%s\033[0m\n' "${indent}" "${label}"

    local -a tips=(
        "Tip: Super + Space opens the Arkyon Menu anywhere"
        "Tip: Super + Alt + Space launches the App Dock & Launcher"
        "Tip: Super + Ctrl + T or Shift+Ctrl+Space switches desktop themes"
        "Tip: Super + Ctrl + A / B / D / N / P opens quick settings panels"
        "Tip: Super + Ctrl + Space cycles curated theme wallpapers"
        "Tip: Super + K shows all interactive Arkyon keybindings"
        "Tip: Click any top-bar icon to open its live settings panel"
    )
    local tip="${tips[$(( (step - 1) % ${#tips[@]} ))]}"
    printf '%s\033[2;37m%s\033[0m\n' "${indent}" "${tip}"
}
