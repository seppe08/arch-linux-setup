# First-party plugins

These plugins ship with Arkyon and are discovered by the shell at startup.
They use the same `manifest.json` contract as third-party plugins; the
only difference is that the shell flags them with `__isFirstParty: true`.
First-party non-bar plugins are enabled unless listed in `disabledPlugins[]`;
`arkyon.bar` is the default bar option and becomes inactive only while another
`kind: "bar"` plugin is selected. Services and keep-loaded panels are mounted
at startup; other panels, overlays, and menus are loaded on demand.

User-installed plugins live alongside these conceptually but on disk under
`~/.config/arkyon/plugins/<plugin-id>/` rather than in this directory.

| Plugin        | id                        | kinds                   | entry point                           |
|---------------|---------------------------|-------------------------|---------------------------------------|
| Bar           | `arkyon.bar`             | `bar`                   | `bar/Bar.qml`                         |
| Image picker  | `arkyon.image-picker`    | `overlay`               | `image-picker/ImagePicker.qml`        |
| Emojis        | `arkyon.emojis`          | `overlay`               | `emojis/Emojis.qml`                   |
| Clipboard mgr | `arkyon.clipboard`       | `overlay`               | `clipboard/Clipboard.qml`             |
| Reminders     | `arkyon.reminders`       | `overlay`               | `reminders/ReminderFlow.qml`          |
| Arkyon menu  | `arkyon.menu`            | `menu`, `bar-widget`    | `menu/Menu.qml`, `menu/BarWidget.qml` |
| Notifications | `arkyon.notifications`   | `service`               | `notifications/Service.qml`           |
| Audio         | `arkyon.audio`           | `bar-widget`            | `panels/audio/Panel.qml`              |
| Bluetooth     | `arkyon.bluetooth`       | `bar-widget`            | `panels/bluetooth/Panel.qml`          |
| Clock         | `arkyon.clock`           | `bar-widget`            | `panels/clock/BarWidget.qml`          |
| Elsewhen      | `arkyon.elsewhen`        | `bar-widget`            | `panels/elsewhen/Panel.qml`           |
| Monitor       | `arkyon.monitor`         | `bar-widget`            | `panels/monitor/Panel.qml`            |
| Network       | `arkyon.network`         | `bar-widget`            | `panels/network/Panel.qml`            |
| Power         | `arkyon.power`           | `bar-widget`            | `panels/power/Panel.qml`              |
| Tailscale     | `arkyon.tailscale`       | `bar-widget`            | `panels/tailscale/Panel.qml`          |
| Agents   | `arkyon.agents`     | `bar-widget`            | `agents/Panel.qml`               |
| Weather       | `arkyon.weather`         | `bar-widget`            | `panels/weather/BarWidget.qml`        |
| Media         | `arkyon.media`           | `service`, `bar-widget` | `services/media/Service.qml`, `services/media/BarWidget.qml` |
| Battery       | `arkyon.battery`         | `service`               | `services/battery/Service.qml`        |
| Idle          | `arkyon.idle`            | `service`               | `services/idle/Service.qml`           |
| Night light   | `arkyon.nightlight`      | `service`               | `services/nightlight/Service.qml`     |
| Remote session | `arkyon.remote-session` | `service`               | `services/remote-session/Service.qml` |
| Lock screen   | `arkyon.lock`            | `service`               | `lock/Service.qml`                    |
| OSD           | `arkyon.osd`             | `panel`                 | `osd/Osd.qml`                         |
| Polkit agent  | `arkyon.polkit`          | `service`               | `polkit/PolkitAgent.qml`              |
| Dock          | `arkyon.dock`            | `service`               | `dock/Dock.qml`                       |

First-party bar-only widgets also carry manifests next to their QML files,
e.g. `bar/widgets/Workspaces.manifest.json`. Rich popup widgets live in their
own plugin directories, each with its own `manifest.json`.

## Bar

The built-in status bar and default full-bar option. Layout lives in the
top-level `bar:` subtree of `~/.config/arkyon/shell.json` (with the shell
providing [`config/arkyon/shell.json`](../../config/arkyon/shell.json) when
the user has no file). See [`bar/README.md`](bar/README.md) for the widget catalogue
and customization schema.

## Image picker

Fullscreen image-grid selector overlay. Used by `arkyon-menu-images`
(wallpaper picker) and `arkyon-theme-switcher` (theme picker) and any
other caller that wants to present a directory of images with previews.

Two ways to drive it:

- Shell-level summon: `arkyon-shell shell summon arkyon.image-picker '<jsonPayload>'`.
  The payload can carry `imageDirs`, `imageRows`, `selectedImage`,
  `selectionFile`, `doneFile`, `showLabels`, `filterable`. Best for
  in-shell callers that already speak JSON.
- Direct IPC target: `arkyon-shell image-selector open <imageDirs> <imageRowsB64> <selectedImage> <selectionFile> <doneFile> <showLabels> <filterable>`.
  Positional args; `imageRowsB64` is base64-encoded so embedded newlines /
  tabs survive the bash argv handoff. This is what `arkyon-menu-images`
  uses. Colors come from the central shell theme singleton; there is no
  per-call override surface.

The selection round-trip remains file-based: callers create a
`selection_file` and `done_file` (both `mktemp`), pass the paths, and
poll `done_file` for existence. The plugin writes the chosen path into
`selection_file` and touches `done_file` when it's done. `cancel` IPC
clears it without writing a selection.

The plugin has `keepLoaded: true` so the layer-shell window survives
between summons within a single shell session.

The carousel renders only the slices that fit on the screen plus one prefetch slice per side, capped at 33 cards. It preserves overlapping delegates during navigation, decodes images asynchronously at card size, and loads the selected preview before its neighbors. Lazy thumbnail preparation runs below normal CPU and I/O priority in one shared worker pool per image list: one worker on single/dual-core machines and at most two on larger machines. Opening and navigating the picker does not wait for that queue to finish.

## Lock screen

Session-lock surface using Quickshell's native `WlSessionLock` and two
separate PAM services: `arkyon-lock-password` for password auth and,
only when fingerprints are enrolled, `arkyon-lock-fingerprint` for
fingerprint auth. It mirrors the previous lock screen field dimensions,
colors, blurred wallpaper, placeholder, and Hyprland-driven corners.
The plugin sets `keepLoaded: true` so a plugin hot-reload (for example
an installed bar widget changing on disk) does not destroy the lock
client while Hyprland still holds the session lock.

## Polkit agent

Theme-aware authentication dialog for privileged actions. It uses
Quickshell's native `Quickshell.Services.Polkit.PolkitAgent` backend and
runs inside the long-lived `arkyon-shell` process, replacing the old
`polkit-gnome-authentication-agent-1` autostart.

## Dock

App dock shown on floating workspaces, and hidden on tiled ones and behind a fullscreen window. Floating is not a Hyprland layout, so the dock reads each workspace's mode through `arkyon-hyprland-workspace-layout-current`, caches it, and is told to read again over `arkyon-shell arkyon.dock refresh` by the layout commands. `arkyon-shell arkyon.dock apps` toggles its grid of every app.

Its settings live in the `dock:` subtree of `shell.json`: `position` (`top`, `bottom`, `left` or `right`) and `pinned` (desktop ids). A `shell.json` without pins uses the defaults. `arkyon dock` sets both.

## Arkyon menu

Quickshell-powered Arkyon command menu.
The menu UI lives in `menu/Menu.qml` as a first-party `menu` plugin and is
summoned through the shell (`arkyon-shell shell summon arkyon.menu ...`),
so it shares the long-running `arkyon-shell` process instead of starting a
second Quickshell instance.

The menu definition lives outside the shell host code:

- defaults: `default/arkyon/arkyon-menu.jsonc`
- user extensions: `~/.config/arkyon/extensions/arkyon-menu.jsonc`

The shell parses both JSONC files at startup (with `watchChanges: true`
so edits take effect without a restart), evaluates `when:` / `checked:`
bash expressions in a single batched subprocess, and executes the
selected `action:` string directly via `Quickshell.execDetached`. The
long-running shell process keeps the parsed menu in memory, so the
keybind → IPC → visible path costs ~30ms cold.

## Coming soon

- `arkyon.theme-switcher` — folds theme switching into the shell.
