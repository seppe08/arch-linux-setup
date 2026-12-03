#!/usr/bin/env bash
# Repository validation script: checks bash syntax, shellcheck, JSON, XML, TOML, and QML.

set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${REPO_DIR}/scripts/lib.sh"

log_section "Validating shell scripts (bash -n)"
mapfile -t sh_files < <(find "${REPO_DIR}" -maxdepth 4 -type f \( -name '*.sh' -o -name '.bashrc' \) | sort)
for f in "${sh_files[@]}"; do
    bash -n "${f}"
    log_ok "bash -n: ${f#"${REPO_DIR}"/}"
done

if command -v shellcheck >/dev/null 2>&1; then
    log_section "Running shellcheck"
    mapfile -t shellcheck_files < <(find "${REPO_DIR}" -maxdepth 4 -type f -name '*.sh' | sort)
    shellcheck -x -P "${REPO_DIR}" "${shellcheck_files[@]}"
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
for rel in ["dotfiles/hypr/settings.json", "dotfiles/hypr/custom-cheatsheet.json"]:
    with open(repo / rel) as f:
        json.load(f)
    print(f"OK json: {rel}")

ET.parse(repo / "dotfiles/fontconfig/fonts.conf")
print("OK xml: dotfiles/fontconfig/fonts.conf")

for rel in ["dotfiles/alacritty/alacritty.toml", "dotfiles/bash/starship.toml"]:
    with open(repo / rel, "rb") as f:
        tomllib.load(f)
    print(f"OK toml: {rel}")
PY

log_section "Validating Python scripts"
python3 -m py_compile "${REPO_DIR}/dotfiles/agent/arch-health-agent.py"
log_ok "py_compile: dotfiles/agent/arch-health-agent.py"

QMLLINT_BIN=""
for candidate in qmllint qmllint-qt6 /usr/lib64/qt6/bin/qmllint /usr/lib/qt6/bin/qmllint; do
    if command -v "${candidate}" >/dev/null 2>&1; then
        QMLLINT_BIN="${candidate}"
        break
    fi
done

if [[ -n "${QMLLINT_BIN}" ]]; then
    log_section "Running qmllint (${QMLLINT_BIN})"
    mapfile -t qml_files < <(find "${REPO_DIR}/dotfiles/quickshell" -type f -name '*.qml' | sort)
    "${QMLLINT_BIN}" "${qml_files[@]}"
    log_ok "qmllint passed"
else
    log_warn "qmllint not installed; skipping QML lint"
fi

log_ok "All available validation checks passed."
