#!/usr/bin/env python3
"""Background system failure watcher & diagnostic agent for Arch + Hyprland + Quickshell."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

HOME = Path.home()
STATE_DIR = HOME / ".local/state/arch-agent"
ALERTS_FILE = STATE_DIR / "alerts.json"
SEEN_FILE = STATE_DIR / "seen.json"
CONFIG_FILE = HOME / ".config/arch-agent/config.env"


def run_cmd(cmd: list[str], timeout: int = 12, stdin_text: str | None = None) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            input=stdin_text,
            text=True,
            capture_output=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout, proc.stderr
    except Exception as exc:
        return 1, "", str(exc)


def load_config() -> dict[str, str]:
    cfg: dict[str, str] = {
        "AGENT_CMD": "",
        "DISK_WARN_PERCENT": "85",
        "JOURNAL_LOOKBACK": "15 min ago",
    }
    if not CONFIG_FILE.is_file():
        return cfg
    for raw in CONFIG_FILE.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        cfg[k.strip()] = v.strip().strip('"').strip("'")
    return cfg


def load_json(path: Path, default: Any) -> Any:
    if not path.is_file():
        return default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return default


def save_json(path: Path, data: Any) -> None:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    tmp.replace(path)


def make_id(kind: str, key: str) -> str:
    return hashlib.sha1(f"{kind}:{key}".encode("utf-8")).hexdigest()[:12]


def suggest_unit_solution(unit: str, scope: str) -> tuple[str, str]:
    flag = "--user " if scope == "user" else ""
    sudo = "" if scope == "user" else "sudo "
    if "NetworkManager" in unit:
        return (
            "NetworkManager failed to start or crashed. Inspect its logs and restart the service.",
            f"{sudo}systemctl {flag}restart {unit} && journalctl {flag}-xeu {unit} -n 40",
        )
    if "pipewire" in unit or "wireplumber" in unit:
        return (
            "Audio daemon failure detected. Restart PipeWire and WirePlumber user services.",
            "systemctl --user restart pipewire pipewire-pulse wireplumber",
        )
    if "grub-btrfsd" in unit:
        return (
            "grub-btrfsd failed (often if /.snapshots or inotify-tools had a transient issue).",
            "sudo systemctl restart grub-btrfsd.service && sudo grub-mkconfig -o /boot/grub/grub.cfg",
        )
    return (
        f"Systemd {scope} unit '{unit}' is in a failed state. Inspect recent logs and attempt a restart.",
        f"journalctl {flag}-xeu {unit} -n 50 --no-pager && {sudo}systemctl {flag}restart {unit}",
    )


def check_failed_units(scope: str) -> list[dict[str, Any]]:
    cmd = ["systemctl"] + (["--user"] if scope == "user" else []) + ["--failed", "--no-legend", "--plain"]
    rc, out, _ = run_cmd(cmd)
    if rc != 0:
        return []
    alerts: list[dict[str, Any]] = []
    for line in out.splitlines():
        parts = line.split()
        if not parts:
            continue
        unit = parts[0]
        jcmd = ["journalctl"] + (["--user"] if scope == "user" else []) + ["-u", unit, "-n", "12", "--no-pager"]
        _, jout, _ = run_cmd(jcmd)
        summary, fix_cmd = suggest_unit_solution(unit, scope)
        alerts.append({
            "id": make_id(f"unit-{scope}", unit),
            "severity": "critical",
            "category": f"Systemd ({scope})",
            "title": f"Failed unit: {unit}",
            "summary": summary,
            "evidence": jout.strip() or line,
            "fixCmd": fix_cmd,
            "aiAnalysis": "",
        })
    return alerts


def check_disk_usage(warn_pct: int) -> list[dict[str, Any]]:
    rc, out, _ = run_cmd(["df", "-P", "/", "/efi", "/home"])
    if rc != 0:
        return []
    alerts: list[dict[str, Any]] = []
    seen_mnt: set[str] = set()
    for line in out.splitlines()[1:]:
        parts = line.split()
        if len(parts) < 6:
            continue
        pct_str, mnt = parts[4].rstrip("%"), parts[5]
        if mnt in seen_mnt:
            continue
        seen_mnt.add(mnt)
        try:
            pct = int(pct_str)
        except ValueError:
            continue
        if pct >= warn_pct:
            fix = (
                "sudo paccache -rk2 && sudo snapper -c root list"
                if mnt != "/efi"
                else "ls -lh /efi && sudo paccache -rk2"
            )
            alerts.append({
                "id": make_id("disk", mnt),
                "severity": "critical" if pct >= 92 else "warning",
                "category": "Storage",
                "title": f"Low disk space on {mnt} ({pct}% used)",
                "summary": f"Filesystem {mnt} is at {pct}% capacity. Prune old pacman cache or Btrfs snapshots.",
                "evidence": line,
                "fixCmd": fix,
                "aiAnalysis": "",
            })
    return alerts


def check_pacman_health() -> list[dict[str, Any]]:
    alerts: list[dict[str, Any]] = []
    lock_file = Path("/var/lib/pacman/db.lck")
    if lock_file.exists():
        rc, _, _ = run_cmd(["pgrep", "-x", "pacman"])
        if rc != 0:
            alerts.append({
                "id": make_id("pacman", "db.lck"),
                "severity": "warning",
                "category": "Pacman",
                "title": "Stale pacman database lock detected",
                "summary": "/var/lib/pacman/db.lck exists while no pacman process is running.",
                "evidence": str(lock_file),
                "fixCmd": "sudo rm -f /var/lib/pacman/db.lck",
                "aiAnalysis": "",
            })

    rc, pacnew_out, _ = run_cmd(["sh", "-c", "find /etc -name '*.pacnew' 2>/dev/null | head -n 10"])
    if rc == 0 and pacnew_out.strip():
        alerts.append({
            "id": make_id("pacman", "pacnew"),
            "severity": "info",
            "category": "Pacman",
            "title": "Unmerged .pacnew configuration files",
            "summary": "Package updates created .pacnew files in /etc. Review them so new defaults aren't missed.",
            "evidence": pacnew_out.strip(),
            "fixCmd": "sudo DIFFPROG='nvim -d' pacdiff",
            "aiAnalysis": "",
        })
    return alerts


def match_journal_pattern(line: str) -> tuple[str, str, str] | None:
    low = line.lower()
    if "amdgpu" in low and ("reset" in low or "hang" in low or "ring" in low):
        return (
            "AMDGPU driver error / GPU reset",
            "Radeon 680M reported a GPU reset or ring timeout. Consider checking linux-lts or recent Mesa updates.",
            "journalctl -k -g amdgpu -n 50 --no-pager",
        )
    if "out of memory" in low or "oom-killer" in low or "earlyoom" in low:
        return (
            "Memory pressure / OOM event",
            "System hit low memory or earlyoom terminated a process. Review zram and heavy browser tabs.",
            "free -h && zramctl && journalctl -u earlyoom -n 30 --no-pager",
        )
    if "btrfs" in low and ("error" in low or "corrupt" in low or "csum" in low):
        return (
            "Btrfs filesystem warning/error",
            "Kernel logged a Btrfs error. Inspect dmesg and check drive SMART health immediately.",
            "sudo btrfs device stats / && journalctl -k -g btrfs -n 40 --no-pager",
        )
    if "hyprland" in low and ("crash" in low or "segfault" in low or "error" in low):
        return (
            "Hyprland compositor error",
            "Hyprland logged an error. Check config syntax or plugin compatibility.",
            "hyprctl version && journalctl --user -t Hyprland -n 40 --no-pager",
        )
    return None


def check_journal_errors(lookback: str) -> list[dict[str, Any]]:
    rc, out, _ = run_cmd(["journalctl", "-p", "err..emerg", "--since", lookback, "--no-pager", "-n", "60"])
    if rc != 0 or not out.strip():
        return []

    grouped: dict[str, dict[str, Any]] = {}
    for line in out.splitlines():
        matched = match_journal_pattern(line)
        if matched:
            title, summary, fix_cmd = matched
            aid = make_id("journal-known", title)
            if aid not in grouped:
                grouped[aid] = {
                    "id": aid,
                    "severity": "warning",
                    "category": "Journal / Kernel",
                    "title": title,
                    "summary": summary,
                    "evidence": line,
                    "fixCmd": fix_cmd,
                    "aiAnalysis": "",
                }
            else:
                grouped[aid]["evidence"] += "\n" + line

    if not grouped and out.strip():
        # Summarize generic recent system errors if any critical lines exist
        lines = [l for l in out.splitlines() if l.strip() and not l.startswith("-- ")]
        if lines:
            sample = "\n".join(lines[-8:])
            # Group by first word/unit tag of latest error line so transient noise doesn't flood
            tag_match = re.search(r"\s([A-Za-z0-9_.-]+)(\[\d+\])?:", lines[-1])
            src = tag_match.group(1) if tag_match else "system"
            aid = make_id("journal-generic", src)
            grouped[aid] = {
                "id": aid,
                "severity": "warning",
                "category": "System Log",
                "title": f"Recent errors from {src}",
                "summary": f"journalctl recorded error-level entries from {src} in the last {lookback}.",
                "evidence": sample,
                "fixCmd": f"journalctl -p err -n 40 --no-pager",
                "aiAnalysis": "",
            }
    return list(grouped.values())


def resolve_agent_cmd(cfg: dict[str, str]) -> list[str] | None:
    custom = cfg.get("AGENT_CMD", "").strip()
    if custom:
        return shlex.split(custom)
    if shutil.which("agy"):
        return ["agy", "--print", "--output-format", "text"]
    if shutil.which("ollama"):
        rc, out, _ = run_cmd(["ollama", "list"], timeout=4)
        if rc == 0:
            for line in out.splitlines()[1:]:
                model = line.split()[0] if line.split() else ""
                if model:
                    return ["ollama", "run", model]
    return None


def analyze_with_ai(alert: dict[str, Any], cfg: dict[str, str]) -> str:
    agent_cmd = resolve_agent_cmd(cfg)
    prompt = (
        "You are an Arch Linux + Hyprland diagnostic agent on a Ryzen 7 7735HS / Radeon 680M / Btrfs laptop.\n"
        f"Issue: {alert['title']}\n"
        f"Category: {alert['category']}\n"
        f"Evidence:\n{alert['evidence']}\n\n"
        "Give a concise root-cause explanation and exact safe commands to verify/fix it."
    )
    if not agent_cmd:
        return (
            "No external AI CLI (agy / ollama) is configured in ~/.config/arch-agent/config.env.\n\n"
            f"Built-in Diagnosis:\n{alert['summary']}\n\n"
            f"Recommended Command:\n{alert['fixCmd']}"
        )

    rc, out, err = run_cmd(agent_cmd, timeout=45, stdin_text=prompt)
    if rc == 0 and out.strip():
        return out.strip()
    return (
        f"AI agent invocation ({' '.join(agent_cmd)}) failed: {err.strip() or 'non-zero exit'}.\n\n"
        f"Fallback Built-in Diagnosis:\n{alert['summary']}\n\n"
        f"Recommended Command:\n{alert['fixCmd']}"
    )


def scan_all(notify: bool = False) -> dict[str, Any]:
    cfg = load_config()
    warn_pct = int(cfg.get("DISK_WARN_PERCENT", "85") or "85")
    lookback = cfg.get("JOURNAL_LOOKBACK", "15 min ago")

    existing_data = load_json(ALERTS_FILE, {"alerts": []})
    prev_by_id = {a["id"]: a for a in existing_data.get("alerts", []) if "id" in a}
    seen: dict[str, str] = load_json(SEEN_FILE, {})

    found = (
        check_failed_units("system")
        + check_failed_units("user")
        + check_disk_usage(warn_pct)
        + check_pacman_health()
        + check_journal_errors(lookback)
    )

    now_iso = datetime.now(timezone.utc).astimezone().strftime("%Y-%m-%d %H:%M:%S")
    merged: list[dict[str, Any]] = []
    for item in found:
        prev = prev_by_id.get(item["id"])
        if prev and prev.get("aiAnalysis"):
            item["aiAnalysis"] = prev["aiAnalysis"]
        item["detectedAt"] = prev.get("detectedAt", now_iso) if prev else now_iso
        merged.append(item)

    agent_cmd = resolve_agent_cmd(cfg)
    payload = {
        "lastScan": now_iso,
        "agentBackend": " ".join(agent_cmd) if agent_cmd else "Built-in Diagnostics (set AGENT_CMD for LLM)",
        "alerts": merged,
    }
    save_json(ALERTS_FILE, payload)

    if notify:
        new_seen: dict[str, str] = {}
        for item in merged:
            aid = item["id"]
            if aid in seen:
                new_seen[aid] = seen[aid]
            else:
                new_seen[aid] = now_iso
                urgency = "critical" if item["severity"] == "critical" else "normal"
                run_cmd([
                    "notify-send",
                    "-a", "Arch Agent",
                    "-u", urgency,
                    item["title"],
                    f"{item['summary']}\nOpen Agent Diagnostics (Super+A) for solutions.",
                ], timeout=5)
        save_json(SEEN_FILE, new_seen)

    return payload


def dismiss_alert(alert_id: str) -> None:
    data = load_json(ALERTS_FILE, {"alerts": []})
    data["alerts"] = [a for a in data.get("alerts", []) if a.get("id") != alert_id]
    save_json(ALERTS_FILE, data)


def analyze_alert_by_id(alert_id: str) -> None:
    cfg = load_config()
    data = load_json(ALERTS_FILE, {"alerts": []})
    for a in data.get("alerts", []):
        if a.get("id") == alert_id:
            a["aiAnalysis"] = analyze_with_ai(a, cfg)
            break
    save_json(ALERTS_FILE, data)


def get_agy_status() -> dict[str, Any]:
    agy_bin = shutil.which("agy")
    if not agy_bin:
        return {
            "available": False,
            "summary": "Antigravity CLI (agy) not found in PATH.",
            "groups": [],
            "sessions": [],
            "activeCount": 0,
        }

    groups: list[dict[str, Any]] = []
    rc_u, out_u, err_u = run_cmd([agy_bin, "usage", "--json"], timeout=20)
    if rc_u == 0 and out_u.strip():
        try:
            parsed = json.loads(out_u)
            raw_groups = parsed.get("command", {}).get("data", {}).get("groups", [])
            for grp in raw_groups:
                buckets_out: list[dict[str, Any]] = []
                for b in grp.get("buckets", []):
                    frac = float(b.get("remaining_fraction", 0.0) or 0.0)
                    pct = max(0, min(100, round(frac * 100)))
                    reset_raw = str(b.get("reset_time", "") or "")
                    reset_local = reset_raw
                    if reset_raw:
                        try:
                            dt = datetime.fromisoformat(reset_raw.replace("Z", "+00:00")).astimezone()
                            reset_local = dt.strftime("%Y-%m-%d %H:%M %Z")
                        except Exception:
                            pass
                    buckets_out.append({
                        "id": b.get("id", ""),
                        "name": b.get("name", ""),
                        "description": b.get("description", ""),
                        "window": b.get("window", ""),
                        "percent": pct,
                        "resetLocal": reset_local,
                    })
                groups.append({
                    "name": grp.get("name", "Models"),
                    "description": grp.get("description", ""),
                    "buckets": buckets_out,
                })
        except Exception:
            pass

    sessions: list[dict[str, Any]] = []
    summary_line = ""
    rc_c, out_c, _ = run_cmd([agy_bin, "conversations", "list", "--sort", "age", "--limit", "30"], timeout=12)
    row_re = re.compile(r"^([0-9a-f-]{36})\s+([0-9.]+\s+[KMGTP]?B)\s+(\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2})\s+(\S+)\s+(.*)$")
    if rc_c == 0 and out_c.strip():
        for raw_line in out_c.splitlines():
            line = raw_line.strip()
            if not line:
                continue
            if line.startswith("Saved conversations:"):
                summary_line = line
                continue
            m = row_re.match(line)
            if m:
                sessions.append({
                    "id": m.group(1),
                    "size": m.group(2),
                    "modified": m.group(3),
                    "status": m.group(4),
                    "title": m.group(5).strip() or "(untitled)",
                })

    sessions.sort(key=lambda s: (1 if s["status"].lower() == "active" else 0, s["modified"]), reverse=True)
    active_count = sum(1 for s in sessions if s["status"].lower() == "active")
    return {
        "available": True,
        "summary": summary_line or f"Saved conversations: {len(sessions)}",
        "usageError": "" if groups else (err_u.strip() or ""),
        "groups": groups,
        "sessions": sessions,
        "activeCount": active_count,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Arch Linux background failure watcher & agent")
    parser.add_argument("--watch", action="store_true", help="Scan and send desktop notifications for new failures")
    parser.add_argument("--scan", action="store_true", help="Run a fresh diagnostic scan and print JSON")
    parser.add_argument("--agy-status", action="store_true", help="Fetch Antigravity CLI usage quota and sessions as JSON")
    parser.add_argument("--analyze", metavar="ID", help="Run agent diagnosis on a specific alert ID")
    parser.add_argument("--dismiss", metavar="ID", help="Dismiss an alert by ID")
    args = parser.parse_args()

    if args.agy_status:
        print(json.dumps(get_agy_status(), indent=2))
        return 0
    if args.dismiss:
        dismiss_alert(args.dismiss)
        return 0
    if args.analyze:
        analyze_alert_by_id(args.analyze)
        return 0
    if args.watch:
        scan_all(notify=True)
        return 0

    result = scan_all(notify=False)
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
