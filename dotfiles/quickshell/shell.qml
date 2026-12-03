import Quickshell
import Quickshell.Io
import "./singletons"
import "./modules"

ShellRoot {
    // Persistent multi-monitor top bar
    Bar {}

    // Floating overlays, drawers & settings window
    Launcher {}
    Notifications {}
    Osd {}
    PowerMenu {}
    Settings {}
    Software {}
    ControlCenter {}
    Cheatsheet {}
    Agent {}

    // IPC endpoints for Hyprland keybindings (`qs ipc call shell ...`)
    IpcHandler {
        target: "shell"

        function toggleLauncher(): void {
            Services.toggleLauncher("apps");
        }

        function toggleClipboard(): void {
            Services.toggleLauncher("clipboard");
        }

        function toggleNotifications(): void {
            Services.toggleNotifications();
        }

        function togglePowerMenu(): void {
            Services.togglePowerMenu();
        }

        function toggleSettings(): void {
            Services.toggleSettings();
        }

        function toggleSoftware(): void {
            Services.toggleSoftware();
        }

        function toggleControlCenter(): void {
            Services.toggleControlCenter();
        }

        function toggleCheatsheet(): void {
            Services.toggleCheatsheet();
        }

        function toggleAgent(): void {
            Services.toggleAgent();
        }

        function toggleRecording(): void {
            Services.toggleRecording();
        }
    }

    // IPC endpoints for hardware OSD (`qs ipc call osd ...`)
    IpcHandler {
        target: "osd"

        function showVolume(): void {
            Services.showOsd("volume");
        }

        function showBrightness(): void {
            Services.showOsd("brightness");
        }
    }
}
