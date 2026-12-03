#!/usr/bin/env bash
# Starts swww wallpaper daemon, applies saved wallpaperPath (or ~/Pictures/wallpaper.*),
# and restores Night Light state if enabled in ~/.config/hypr/settings.json.

set -euo pipefail

swww-daemon >/dev/null 2>&1 &

for _ in {1..20}; do
    if swww query >/dev/null 2>&1; then
        break
    fi
    sleep 0.1
done

settings_file="${HOME}/.config/hypr/settings.json"
saved_wallpaper=""
if [[ -f "${settings_file}" ]] && command -v python3 >/dev/null 2>&1; then
    saved_wallpaper="$(python3 -c '
import json, sys
try:
    with open(sys.argv[1]) as f:
        d = json.load(f)
    print(d.get("wallpaperPath", ""))
except Exception:
    pass
' "${settings_file}")"
fi

wallpaper=""
if [[ -n "${saved_wallpaper}" && -f "${saved_wallpaper}" ]]; then
    wallpaper="${saved_wallpaper}"
else
    for ext in png jpg jpeg webp; do
        if [[ -f "${HOME}/Pictures/wallpaper.${ext}" ]]; then
            wallpaper="${HOME}/Pictures/wallpaper.${ext}"
            break
        fi
    done
fi

if [[ -n "${wallpaper}" ]]; then
    swww img "${wallpaper}" --transition-type fade --transition-duration 0.6
else
    swww clear 282828
fi

# Restore Night Light if enabled
if [[ -f "${settings_file}" ]] && command -v python3 >/dev/null 2>&1; then
    nl_temp="$(python3 -c '
import json, sys
try:
    with open(sys.argv[1]) as f:
        d = json.load(f)
    if d.get("nightLightEnabled"):
        print(int(d.get("nightLightTemp", 4500)))
except Exception:
    pass
' "${settings_file}")"
    if [[ -n "${nl_temp}" ]]; then
        sleep 0.5
        hyprctl hyprsunset temperature "${nl_temp}" >/dev/null 2>&1 || true
    fi
fi
