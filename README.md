# Arkyon (`ArchLinuxSetup`)

Automated, start-to-finish Arch-based **Arkyon** installer and modern **Hyprland + Quickshell** desktop distribution tailored for an all-AMD laptop:

- **CPU & GPU:** Universal x86_64 auto-detection (`amd-ucode` / `intel-ucode` + AMD `vulkan-radeon`, Intel `vulkan-intel` + `intel-media-driver`, NVIDIA `nvidia-open`, or QEMU/VM `mesa`), tuned for AMD Ryzen + Radeon 680M laptops (`amd_pstate=active`, `power-profiles-daemon`)
- **RAM:** 16 GB (12 GB OS + 4 GB shared VRAM) tuned with `zram-generator` (8 GiB `zstd` compressed RAM swap)
- **Storage:** 512 GB SSD on **Btrfs** (`zstd` compression, `noatime`, `discard=async`, `fstrim.timer`) with optional **LUKS2 full-disk encryption** + **Snapper (`factory-baseline` + rollback)**
- **Boot & Login:** **Limine** (default) or **GRUB** (`grub-btrfs`) + **Plymouth** graphical boot splash -> `greetd` auto-login straight into Hyprland `StartupCover` (with automatic `hyprlock` on login when LUKS is disabled, and `tuigreet` fallback on logout)
- **Desktop:** **Hyprland** (0.55+ Lua config with tuned Bezier animations & `StartupCover`) + unified **Quickshell** (QtQuick/QML bar, app launcher, clipboard picker, notification center + toasts, volume/brightness OSD, power menu) + `hyprlock`, `hypridle`, `awww`, `satty`
- **Unified Theme Engine:** 26 dark & light `colors.toml` palettes + matching bundled `backgrounds/default.png` wallpapers rendered via `arkyon theme set` across Quickshell, Hyprland, Alacritty, Starship, `btop`, `hyprlock`, Neovim, `awww`, and GTK light/dark modes
- **Installer & Single-Stage ISO Builder:** `gum`-powered TUI wizard + progress dashboard (`./install.sh --dry-run` preview supported) and custom Arch ISO builder (`iso/build-iso.sh`) that pre-bakes `arkyon-root.sfs` for single-stage offline installation (plus `iso/test-iso.sh` QEMU UEFI runner)
- **Default Apps:** Alacritty, Brave Browser (`brave-bin`), Bash + Starship, Nautilus, Loupe (Image Viewer), Neovim, VLC, File Roller
- **Pre-configured Defaults:** Full XDG MIME associations (`~/.config/mimeapps.list`), `xdg-terminals.list` (`Alacritty.desktop`), `xdg-user-dirs`, Fontconfig weak fallback (`Inter` -> `Symbols Nerd Font` for icons only), GTK 3/4 + Qt5/Qt6 dark theme (`adw-gtk3-dark` + `Papirus-Dark`), and starter Neovim config (`~/.config/nvim/init.lua`)

---

## Repository Layout

```text
ArchLinuxSetup/
├── config.env                  # Editable install configuration (user, hostname, bootloader, LUKS, theme)
├── install.sh                  # Stage 1 (Live ISO): gum TUI wizard, GPT + optional LUKS2 + Btrfs, pacstrap, chroot
├── post-install.sh             # Stage 2 (First boot): system, hardware, Hyprland, Quickshell, dotfiles
├── assets/logo.txt             # Centered ASCII banner for the TUI installer
├── bin/
│   ├── arkyon                  # Unified Arkyon CLI (`arkyon theme|menu|bar|snapshot|update|doctor|version`)
│   ├── arkyon-theme-set        # Unified template theme engine (retints desktop, terminal, GTK, Neovim, Hyprlock)
│   ├── arkyon-theme-list       # List all 26 dark & light themes with true-color swatches
│   ├── arkyon-menu             # Interactive Arkyon TUI control menu
│   ├── arkyon-bar              # Live bar style (`opaque|glassy|clear`) and position (`top|bottom`) CLI
│   ├── arkyon-snapshot         # Snapper Btrfs snapshot helper (`list|create|rollback`)
│   ├── arkyon-update           # Safe system upgrade + orphan cleanup + theme resync
│   ├── arkyon-doctor           # System health & diagnostics check
│   └── arkyon-about            # Arkyon system & theme summary card
├── themes/<name>/colors.toml   # 26 Arkyon theme palettes (dark + light)
├── templates/*.tpl             # App color/config templates rendered by arkyon-theme-set
├── iso/
│   ├── build-iso.sh            # Custom Arch ISO builder (mkarchiso + releng overlay)
│   ├── test-iso.sh             # Boot built ISO in QEMU/KVM UEFI VM
│   └── overlay/                # Live ISO autologin + Tokyo Night console entrypoint
├── scripts/
│   ├── lib.sh                  # Shared logging, pacman/AUR, service, and file helpers
│   ├── tui.sh                  # Charmbracelet gum helpers + pure-Bash ANSI fallbacks + progress bar
│   ├── chroot.sh               # Chroot setup: locale, user, Plymouth, mkinitcpio (LUKS/Btrfs), Limine/GRUB
│   ├── 01-system.sh            # UFW firewall, earlyoom, paccache, reflector, Snapper + baseline snapshot, paru
│   ├── 02-hardware.sh          # Mesa/Vulkan/VA-API, PipeWire, power profiles, Bluetooth, CUPS, logind
│   ├── 03-desktop.sh           # greetd+tuigreet, Hyprland, Quickshell, Qt6, apps, fonts, theming
│   ├── 04-dotfiles.sh          # Deploys configs into ~/.config, ~/.local/bin, and applies active theme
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

### 3. Preview or Run Stage 1 (Base System)
You can preview the interactive `gum` TUI wizard and simulated dashboard safely on any machine first:
```bash
chmod +x install.sh
./install.sh --dry-run
```
On the Arch Linux Live ISO, run the real installer as root:
```bash
./install.sh
```
`install.sh` guides you through user/disk/bootloader (`limine` or `grub`), optional **LUKS2 encryption**, and initial theme selection, confirms `WIPE /dev/...` before touching any disk, installs the base system + dual kernels (`linux` and `linux-lts`) + Plymouth, and stages Stage 2 in your new user's home directory.

### Optional: Build & Test in a Full QEMU/KVM UEFI VM (`iso/`)
Run the one-shot VM setup script on your Arch machine (installs `archiso`, `squashfs-tools`, `qemu-desktop`, `edk2-ovmf`, `gum`, `shellcheck`, builds the pre-baked ISO, creates a 40 GB virtual disk + UEFI NVRAM, and launches the VM):
```bash
./iso/setup-vm.sh
```
In the VM installer, pick `/dev/vda` as the target disk. After installation finishes (`poweroff` inside the VM), boot the installed OS directly from disk (no ISO attached) to test Plymouth -> `greetd` -> Hyprland -> Quickshell:
```bash
./iso/test-iso.sh --disk     # Boot installed VM disk
./iso/test-iso.sh --reset    # Wipe VM disk for a fresh install test
```
The built ISO pre-bakes `arkyon-root.sfs` so `install.sh` runs completely offline in a single stage and boots straight from Plymouth into your Arkyon Hyprland desktop.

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
| `Super + Alt + Space` | Open **Arkyon Menu** (Style, Trigger, Setup, Install, Update, System) |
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
