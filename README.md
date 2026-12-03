# ArchLinuxSetup

Automated, start-to-finish Arch Linux installer and modern **Hyprland + Quickshell** desktop configuration tailored for an all-AMD laptop:

- **CPU:** AMD Ryzen 7 7735HS (`amd-ucode`, `amd_pstate=active`, `power-profiles-daemon`)
- **iGPU:** AMD Radeon 680M (`mesa`, `lib32-mesa`, `vulkan-radeon`, `lib32-vulkan-radeon`, `libva-utils`)
- **RAM:** 16 GB (12 GB OS + 4 GB shared VRAM) tuned with `zram-generator` (8 GiB `zstd` compressed RAM swap)
- **Storage:** 512 GB SSD on **Btrfs** (`zstd` compression, `noatime`, `discard=async`, `fstrim.timer`) with **Snapper + GRUB bootable snapshots**
- **Desktop:** **Hyprland** (0.55+ Lua config) + unified **Quickshell** (QtQuick/QML bar, app launcher, clipboard picker, notification center + toasts, volume/brightness OSD, power menu) + `greetd`/`tuigreet`, `hyprlock`, `hypridle`, `swww`, `satty`
- **Default Apps:** Alacritty, Brave Browser (`brave-bin`), Bash + Starship, Nautilus, Loupe (Image Viewer), Neovim, VLC, File Roller
- **Pre-configured Defaults:** Full XDG MIME associations (`~/.config/mimeapps.list`), `xdg-terminals.list` (`Alacritty.desktop`), `xdg-user-dirs`, Fontconfig weak fallback (`Inter` -> `Symbols Nerd Font` for icons only), GTK 3/4 + Qt5/Qt6 dark theme (`adw-gtk3-dark` + `Papirus-Dark`), and starter Neovim config (`~/.config/nvim/init.lua`)

---

## Repository Layout

```text
ArchLinuxSetup/
├── config.env                  # Editable install configuration (user, hostname, timezone, limits)
├── install.sh                  # Stage 1 (Live ISO): GPT + Btrfs subvolumes, pacstrap, chroot
├── post-install.sh             # Stage 2 (First boot): system, hardware, Hyprland, Quickshell, dotfiles
├── scripts/
│   ├── lib.sh                  # Shared logging, pacman/AUR, service, and file helpers
│   ├── chroot.sh               # Chroot setup: locale, user, sudo, mkinitcpio, GRUB, Stage 2 hook
│   ├── 01-system.sh            # UFW firewall, earlyoom, paccache, reflector, Snapper + grub-btrfs, paru
│   ├── 02-hardware.sh          # Mesa/Vulkan/VA-API, PipeWire, power profiles, Bluetooth, CUPS, logind
│   ├── 03-desktop.sh           # greetd+tuigreet, Hyprland, Quickshell, Qt6, apps, fonts, theming
│   ├── 04-dotfiles.sh          # Deploys configs into ~/.config and ~/.bashrc
│   ├── 05-optional.sh          # Sudoless Docker + optional gaming, dev, and QEMU/KVM stacks
│   └── check.sh                # Syntax & schema checker (bash, shellcheck, JSON, XML, TOML, qmllint)
└── dotfiles/
    ├── agent/{arch-health-agent.py,config.env}
    ├── alacritty/alacritty.toml
    ├── bash/{.bashrc,starship.toml}
    ├── brave/brave-flags.conf
    ├── environment.d/wayland.conf
    ├── fontconfig/fonts.conf
    ├── gtk/settings.ini
    ├── hypr/{hyprland.lua,hyprlock.conf,hypridle.conf,settings.json,user-overrides.lua,custom-cheatsheet.json,autostart-wallpaper.sh}
    ├── nvim/init.lua
    ├── qt/qtct.conf
    ├── systemd/arch-health-agent.{service,timer}
    ├── xdg/{mimeapps.list,xdg-terminals.list}
    └── quickshell/
        ├── shell.qml           # ShellRoot + IPC endpoints (`qs ipc call shell/osd ...`)
        ├── singletons/         # Theme.qml, Services.qml (PipeWire, UPower, Brightness, Notifications, Settings, Agent)
        └── modules/            # Bar, Launcher, Notifications, ControlCenter, Cheatsheet, Agent, Osd, PowerMenu, Settings, Software
```

---

## Partition & Btrfs Layout

Stage 1 (`install.sh`) formats the selected disk with GPT:

1. **EFI System Partition (`/efi`):** `1024 MiB` FAT32 — keeping `/boot` inside the `@` Btrfs subvolume ensures kernels and initramfs stay synchronized with Snapper rollbacks.
2. **Btrfs Root Partition:** Remaining space with subvolumes:
   - `@` -> `/`
   - `@home` -> `/home`
   - `@log` -> `/var/log`
   - `@pkg` -> `/var/cache/pacman/pkg`
   - `@docker` -> `/var/lib/docker`
   - `@snapshots` -> `/.snapshots`

---

## Quick Start (Bare-Metal Install)

### 1. Boot the Arch Linux Live ISO
Ensure **UEFI** is enabled (and Secure Boot disabled in firmware unless you sign your own kernels).

If using Wi-Fi on the live ISO:
```bash
iwctl
# Inside iwctl:
station wlan0 scan
station wlan0 get-networks
station wlan0 connect "YourWiFiSSID"
exit
```

### 2. Clone or Copy `ArchLinuxSetup`
```bash
pacman -Sy --noconfirm git
git clone <your-repo-url> ArchLinuxSetup
cd ArchLinuxSetup
```
*(Or copy this folder onto a second USB drive and mount it.)*

Optionally edit `config.env` beforehand (e.g., set `USERNAME`, `TIMEZONE`, `REFLECTOR_COUNTRIES`). Any empty field will be prompted interactively.

### 3. Run Stage 1 (Base System)
```bash
chmod +x install.sh
./install.sh
```
`install.sh` will ask for confirmation (`WIPE /dev/...`) before touching any disk, install the base system + dual kernels (`linux` and `linux-lts`) + GRUB, and stage Stage 2 in your new user's home directory.

### 4. Reboot & Run Stage 2
Remove the USB drive and run:
```bash
reboot
```
Log in with your new username and password. Stage 2 (`~/ArchLinuxSetup/post-install.sh`) starts automatically on first login:
- If you are on Wi-Fi and offline after reboot, `post-install.sh` automatically opens `nmtui` so you can connect before downloading packages.
- Once Stage 2 finishes, reboot one final time (`sudo reboot`) to land in `tuigreet` -> Hyprland + Quickshell.

You can also run individual Stage 2 modules anytime:
```bash
~/ArchLinuxSetup/post-install.sh 04-dotfiles.sh
```

---

## Hyprland + Quickshell Keybindings

| Shortcut | Action |
| --- | --- |
| `Super + Return` | Open **Alacritty** terminal |
| `Super + Space` | Open **Quickshell App Launcher** |
| `Super + V` | Open **Quickshell Clipboard History** (`cliphist`) |
| `Super + N` | Toggle **Quickshell Notification Center** |
| `Super + C` | Toggle **Quickshell Control Center** (Wi-Fi, BT, Media, Night Light) |
| `Super + Shift + ?` | Open **Keybind Explorer** (tabbed shortcuts browser) |
| `Super + A` | Open **Agent & System Panel** (Antigravity quota/sessions + health alerts) |
| `Super + Shift + C` | **Color Picker** (`hyprpicker`, copies hex to clipboard) |
| `Super + Shift + R` | Toggle **Screen Recording** (`wf-recorder` -> `~/Videos/Recordings`) |
| `Super + ,` | Open **Hyprland Settings** floating window |
| `Super + I` | Open **Software Installer** (`Pacman` / `AUR` tabs) |
| `Super + Escape` | Toggle **Quickshell Power Menu** |
| `Super + E` | Open **Nautilus** file explorer |
| `Super + B` | Open **Brave Browser** |
| `Super + L` | Lock screen (**Hyprlock**) |
| `Print` | Region screenshot -> **Satty** annotator |
| `Shift + Print` | Fullscreen screenshot -> **Satty** annotator |
| `Super + Q` | Close focused window |
| `Super + F` | Toggle fullscreen |
| `Super + T` | Toggle floating |
| `Super + Arrow Keys` | Move focus between windows |
| `Super + 1..9` | Switch to workspace `1..9` |
| `Super + Shift + 1..9` | Move active window to workspace `1..9` |
| `3-finger swipe L/R` | Switch workspaces on touchpad |
| `Super + Shift + M` | Exit Hyprland session |

> **Tips:**
> - **Quickshell hot-reloads** automatically whenever you edit any file in `~/.config/quickshell/`.
> - **Wallpaper:** Drop images into `~/Pictures/Wallpapers/` and pick one in **Settings -> Theme -> Wallpapers** (or drop `~/Pictures/wallpaper.png`).
> - **Sudoless Docker:** Enabled by default (`ENABLE_DOCKER="true"` in `config.env`) with `docker`, `docker-compose`, `docker-buildx`, log rotation in `/etc/docker/daemon.json`, isolated `@docker` Btrfs subvolume, and `docker` group membership.
> - **Optional Bundles:** Enable `ENABLE_GAMING`, `ENABLE_DEV`, or `ENABLE_VIRTUALIZATION` in `config.env` before running Stage 2 (or run `~/ArchLinuxSetup/post-install.sh 05-optional.sh`).
> - **Custom Keybind Tabs:** Add extra tabs/entries for any tool (e.g. `Tmux`, `Lazygit`) inside `~/.config/hypr/custom-cheatsheet.json` and they appear automatically in **Keybind Explorer** (`Super + Shift + ?`).
> - **Background Health & Antigravity Panel:** `arch-health-agent.timer` checks systemd failed units, `journalctl` errors, Btrfs/disk capacity, and pacman health every 3 minutes, notifies you early, and lets you inspect/solve issues via `agy --print` in **Agent & System Panel** (`Super + A`). The **Antigravity** tab also shows live `agy usage` quotas and active/idle `agy` sessions with one-click resume.
> - **Bar interactions:** Scroll on the Volume or Brightness pill to adjust levels; click the Power Profile pill to cycle Power Saver / Balanced / Performance; right-click the Bell pill to toggle Do Not Disturb.
> - **Clipboard & Notifications:** In Clipboard mode (`Super + V`), you can delete individual items (`✕`) or wipe history; in the Notification Panel (`Super + N`), apps with interactive actions render clickable action buttons and critical alerts stay pinned until dismissed.

---

## Recovery & Btrfs Snapshots

Every `pacman` upgrade/install automatically creates pre/post Snapper snapshots, and `grub-btrfsd` exposes them in the GRUB menu:

- **If an update breaks boot or graphics:** Reboot -> select **Arch Linux snapshots** in GRUB -> boot a working snapshot, then restore with `sudo snapper rollback <id>`.
- **List snapshots manually:** `sudo snapper -c root list`
- **Create a manual snapshot before risky tweaks:** `sudo snapper -c root create -d "before-tweak"`
- **Fallback kernel:** Select `linux-lts` in GRUB Advanced Options.
