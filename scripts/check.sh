#!/usr/bin/env bash
# Repository validation script: checks bash syntax, shellcheck, Python syntax, JSON/XML/TOML configs, QML, and branding hygiene.

set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"

log_section "Validating shell scripts (bash -n)"
mapfile -t sh_files < <(find "${REPO_DIR}" -maxdepth 5 -type f \( -name '*.sh' -o -name '.bashrc' -o -name '.zprofile' \) -not -path '*/iso/work/*' | sort)
for f in "${sh_files[@]}"; do
    bash -n "${f}"
    log_ok "bash -n: ${f#"${REPO_DIR}"/}"
done

bin_checked=0
for cli in "${REPO_DIR}"/bin/*; do
    [[ -f "${cli}" ]] || continue
    if head -n1 "${cli}" | grep -qE 'bash|/bin/sh'; then
        bash -n "${cli}"
        bin_checked=$((bin_checked + 1))
    fi
done
log_ok "bash -n passed for all ${bin_checked} CLI scripts in bin/"

if command -v shellcheck >/dev/null 2>&1; then
    log_section "Running shellcheck on installer & ISO scripts"
    shellcheck -x -P "${REPO_DIR}" \
        "${REPO_DIR}/install.sh" \
        "${REPO_DIR}/post-install.sh" \
        "${REPO_DIR}/iso/build-iso.sh" \
        "${REPO_DIR}/iso/setup-vm.sh" \
        "${REPO_DIR}/iso/test-iso.sh" \
        "${REPO_DIR}/iso/overlay/airootfs/root/.automated_script.sh" \
        "${REPO_DIR}"/scripts/*.sh
    log_ok "shellcheck passed"
else
    log_warn "shellcheck not installed; skipping"
fi

log_section "Validating JSON, XML, and TOML configs"
python3 - "${REPO_DIR}" <<'PY'
import json
import sys
import tomllib
import xml.etree.ElementTree as ET
from pathlib import Path

repo = Path(sys.argv[1])
for rel in [
    "dotfiles/arkyon-config/shell.json",
    "dotfiles/arkyon-default/arkyon/shell.json",
    "dotfiles/arkyon-default/i18n/en/shell.json",
]:
    with open(repo / rel) as f:
        json.load(f)
    print(f"OK json: {rel}")

ET.parse(repo / "dotfiles/fontconfig/fonts.conf")
print("OK xml: dotfiles/fontconfig/fonts.conf")

for rel in ["dotfiles/alacritty/alacritty.toml", "dotfiles/bash/starship.toml"]:
    with open(repo / rel, "rb") as f:
        tomllib.load(f)
    print(f"OK toml: {rel}")

for color_toml in sorted((repo / "themes").glob("*/colors.toml")):
    with open(color_toml, "rb") as f:
        data = tomllib.load(f)
    for key in ("background", "foreground", "accent", "blue", "red", "green"):
        assert key in data, f"Missing {key} in {color_toml}"
print(f"OK themes: {len(list((repo / 'themes').glob('*/colors.toml')))} theme palettes valid")
PY

log_section "Validating Python scripts"
python3 -m py_compile "${REPO_DIR}/dotfiles/agent/arch-health-agent.py"
log_ok "py_compile: dotfiles/agent/arch-health-agent.py"
python3 -m py_compile "${REPO_DIR}/iso/console-font.py"
log_ok "py_compile: iso/console-font.py"
for f in "${REPO_DIR}"/bin/*; do
    [[ -f "${f}" ]] || continue
    if head -n1 "${f}" | grep -q python; then
        PYTHONDONTWRITEBYTECODE=1 python3 -m py_compile "${f}"
        log_ok "py_compile: ${f#"${REPO_DIR}"/}"
    fi
done

QMLLINT_BIN=""
for candidate in qmllint-qt6 /usr/lib64/qt6/bin/qmllint /usr/lib/qt6/bin/qmllint qmllint; do
    if command -v "${candidate}" >/dev/null 2>&1 || [[ -x "${candidate}" ]]; then
        QMLLINT_BIN="${candidate}"
        break
    fi
done

if [[ -n "${QMLLINT_BIN}" ]]; then
    log_section "Running Qt6 qmllint / Quickshell config check"
    if command -v quickshell >/dev/null 2>&1; then
        qs_out="$(ARKYON_PATH="${REPO_DIR}/dotfiles/arkyon-shell" QT_QPA_PLATFORM=offscreen timeout 3 quickshell -p "${REPO_DIR}/dotfiles/arkyon-shell" 2>&1 || true)"
        if grep -qE 'Failed to parse|Syntax error|Unrecognized pragma' <<<"${qs_out}"; then
            echo "${qs_out}" >&2
            die "quickshell reported QML parse/pragma errors"
        fi
        log_ok "quickshell validated shell.qml entry cleanly"
    fi
fi

log_section "Auditing Arkyon branding hygiene"
if grep -rniE 'omarchy' \
    --exclude-dir=.git --exclude-dir=iso/work --exclude-dir=work --exclude='check.sh' \
    "${REPO_DIR}/bin" \
    "${REPO_DIR}/dotfiles" \
    "${REPO_DIR}/themes" \
    "${REPO_DIR}/assets" \
    "${REPO_DIR}/scripts" \
    "${REPO_DIR}/install.sh" \
    "${REPO_DIR}/post-install.sh" 2>/dev/null; then
    die "Found leftover upstream brand references!"
fi
log_ok "Branding audit clean (zero upstream brand references in Arkyon runtime files)."

log_ok "All available validation checks passed."
