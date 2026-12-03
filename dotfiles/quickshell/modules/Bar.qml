import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../singletons"

Scope {
    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: barWindow
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }
            margins {
                top: 8
                left: 10
                right: 10
            }
            implicitHeight: Theme.barHeight
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell-bar"

            RowLayout {
                anchors.fill: parent
                spacing: 8

                // LEFT: Launcher pill + Workspaces + Active Window
                RowLayout {
                    spacing: 6
                    Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter

                    // Arch / Launcher Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: 36
                        radius: Theme.radiusMedium
                        color: launcherMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: "󰣇"
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.pixelSize: 16
                        }

                        MouseArea {
                            id: launcherMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleLauncher("apps")
                        }
                    }

                    // Hyprland Workspaces Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: wsRow.implicitWidth + 14
                        radius: Theme.radiusMedium
                        color: Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        RowLayout {
                            id: wsRow
                            anchors.centerIn: parent
                            spacing: 4

                            Repeater {
                                model: Hyprland.workspaces

                                delegate: Rectangle {
                                    id: wsPill
                                    required property var modelData
                                    readonly property bool isCurrent: modelData.focused || modelData.active

                                    visible: modelData.id > 0
                                    implicitWidth: 26
                                    implicitHeight: 24
                                    radius: Theme.radiusSmall
                                    color: wsPill.isCurrent ? Theme.blue : (wsMouse.containsMouse ? Theme.surface0 : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        text: wsPill.modelData.id
                                        color: wsPill.isCurrent ? Theme.base : Theme.subtext
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: wsPill.isCurrent
                                    }

                                    MouseArea {
                                        id: wsMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wsPill.modelData.activate()
                                    }
                                }
                            }
                        }
                    }

                    // Active Window Title Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: Math.min(280, winTitle.implicitWidth + 24)
                        radius: Theme.radiusMedium
                        color: Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle
                        visible: (Hyprland.activeToplevel?.title ?? "") !== ""

                        Text {
                            id: winTitle
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: Hyprland.activeToplevel?.title ?? ""
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeNormal
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // CENTER: Clock Pill
                Rectangle {
                    implicitHeight: Theme.barHeight - 4
                    implicitWidth: clockText.implicitWidth + 26
                    radius: Theme.radiusMedium
                    color: Theme.panelBg
                    border.width: 1
                    border.color: Theme.borderSubtle

                    Text {
                        id: clockText
                        anchors.centerIn: parent
                        text: Qt.formatDateTime(Services.clock.date, "ddd MMM d  HH:mm")
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeNormal
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }

                // RIGHT: PowerProfile, Audio, Brightness, Battery, Tray, Notifications, Power
                RowLayout {
                    spacing: 6
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                    // Power Profile Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: ppLabel.implicitWidth + 20
                        radius: Theme.radiusMedium
                        color: ppMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: ppLabel
                            anchors.centerIn: parent
                            text: Services.powerProfileIcon()
                            color: Theme.teal
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: ppMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.cyclePowerProfile()
                        }
                    }

                    // Audio Volume Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: volLabel.implicitWidth + 22
                        radius: Theme.radiusMedium
                        color: volMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: volLabel
                            anchors.centerIn: parent
                            text: Services.audioMuted
                                ? " Muted"
                                : ((Services.volumePercent > 50 ? " " : " ") + Services.volumePercent + "%")
                            color: Services.audioMuted ? Theme.subtext : Theme.blue
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: volMouse
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    Services.runDetached(["pavucontrol"]);
                                } else {
                                    Services.toggleMute();
                                    Services.showOsd("volume");
                                }
                            }
                            onWheel: (wheel) => {
                                Services.stepVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                            }
                        }
                    }

                    // Brightness Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: briLabel.implicitWidth + 22
                        radius: Theme.radiusMedium
                        color: briMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: briLabel
                            anchors.centerIn: parent
                            text: " " + Services.brightnessPercent + "%"
                            color: Theme.yellow
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: briMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onWheel: (wheel) => {
                                Services.stepBrightness(wheel.angleDelta.y > 0 ? "+5%" : "5%-");
                            }
                        }
                    }

                    // Battery Pill
                    Rectangle {
                        visible: Services.batteryAvailable
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: batLabel.implicitWidth + 22
                        radius: Theme.radiusMedium
                        color: Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            id: batLabel
                            anchors.centerIn: parent
                            text: Services.batteryIcon() + " " + Services.batteryPercent + "%"
                            color: {
                                if (Services.batteryCharging) return Theme.green;
                                if (Services.batteryPercent <= 12) return Theme.red;
                                if (Services.batteryPercent <= 25) return Theme.yellow;
                                return Theme.text;
                            }
                            font.family: Theme.fontFamily
                            font.weight: Theme.fontWeight
                            font.pixelSize: Theme.fontSizeNormal
                        }
                    }

                    // System Tray Pill (nm-applet, blueman, apps)
                    Rectangle {
                        visible: SystemTray.items.values.length > 0
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: trayRow.implicitWidth + 16
                        radius: Theme.radiusMedium
                        color: Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        RowLayout {
                            id: trayRow
                            anchors.centerIn: parent
                            spacing: 8

                            Repeater {
                                model: SystemTray.items

                                delegate: Item {
                                    id: trayDelegate
                                    required property var modelData
                                    implicitWidth: 18
                                    implicitHeight: 18

                                    IconImage {
                                        anchors.fill: parent
                                        source: trayDelegate.modelData.icon
                                        mipmap: true
                                    }

                                    QsMenuAnchor {
                                        id: trayMenu
                                        menu: trayDelegate.modelData.menu
                                        anchor.item: trayDelegate
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton && trayDelegate.modelData.hasMenu) {
                                                trayMenu.open();
                                            } else {
                                                trayDelegate.modelData.activate();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Notification Bell Pill
                    Rectangle {
                        id: bellPill
                        readonly property int notifCount: Services.notificationServer.trackedNotifications.values.length
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: bellLabel.implicitWidth + 20
                        radius: Theme.radiusMedium
                        color: Services.notificationsOpen || bellMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Services.notificationsOpen ? Theme.borderStrong : Theme.borderSubtle

                        Text {
                            id: bellLabel
                            anchors.centerIn: parent
                            text: {
                                if (Services.doNotDisturb) return "";
                                return bellPill.notifCount > 0 ? (" " + bellPill.notifCount) : "";
                            }
                            color: Services.doNotDisturb ? Theme.subtext : (bellPill.notifCount > 0 ? Theme.mauve : Theme.text)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: bellMouse
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    Services.doNotDisturb = !Services.doNotDisturb;
                                } else {
                                    Services.toggleNotifications();
                                }
                            }
                        }
                    }

                    // Recording Indicator Pill (visible while wf-recorder is running)
                    Rectangle {
                        visible: Services.recordingActive
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: recLbl.implicitWidth + 18
                        radius: Theme.radiusMedium
                        color: Theme.red

                        Text {
                            id: recLbl
                            anchors.centerIn: parent
                            text: "● REC"
                            color: Theme.base
                            font.family: Theme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleRecording()
                        }
                    }

                    // Agent Health & Antigravity Sessions Pill
                    Rectangle {
                        id: agentPill
                        readonly property int alertCount: Services.agentAlerts.length
                        readonly property int activeAgents: Services.agyActiveCount
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: (agentPill.alertCount > 0 || agentPill.activeAgents > 0) ? (agentLbl.implicitWidth + 20) : 36
                        radius: Theme.radiusMedium
                        color: Services.agentOpen || agentMouse.containsMouse
                            ? Theme.surface0
                            : (agentPill.alertCount > 0 ? Theme.red : Theme.panelBg)
                        border.width: 1
                        border.color: Services.agentOpen ? Theme.borderStrong : Theme.borderSubtle

                        Text {
                            id: agentLbl
                            anchors.centerIn: parent
                            text: {
                                if (agentPill.alertCount > 0) return "󰚩 " + agentPill.alertCount;
                                if (agentPill.activeAgents > 0) return "󰚩 " + agentPill.activeAgents;
                                return "󰚩";
                            }
                            color: {
                                if (agentPill.alertCount > 0 && !Services.agentOpen && !agentMouse.containsMouse) return Theme.base;
                                if (agentPill.alertCount > 0) return Theme.red;
                                if (agentPill.activeAgents > 0) return Theme.blue;
                                return Theme.green;
                            }
                            font.family: Theme.fontFamily
                            font.weight: (agentPill.alertCount > 0 || agentPill.activeAgents > 0) ? Font.Bold : Theme.fontWeight
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: agentMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleAgent()
                        }
                    }

                    // Control Center Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: 36
                        radius: Theme.radiusMedium
                        color: Services.controlCenterOpen || ccMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Services.controlCenterOpen ? Theme.borderStrong : Theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: "󰒓"
                            color: Theme.teal
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                        }

                        MouseArea {
                            id: ccMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleControlCenter()
                        }
                    }

                    // Software Installer Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: 36
                        radius: Theme.radiusMedium
                        color: Services.softwareOpen || swMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Services.softwareOpen ? Theme.borderStrong : Theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: "󰏖"
                            color: Theme.green
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                        }

                        MouseArea {
                            id: swMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleSoftware()
                        }
                    }

                    // Settings Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: 36
                        radius: Theme.radiusMedium
                        color: Services.settingsOpen || cfgMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Services.settingsOpen ? Theme.borderStrong : Theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: ""
                            color: Theme.blue
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeNormal
                        }

                        MouseArea {
                            id: cfgMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.toggleSettings()
                        }
                    }

                    // Power Menu Pill
                    Rectangle {
                        implicitHeight: Theme.barHeight - 4
                        implicitWidth: 36
                        radius: Theme.radiusMedium
                        color: Services.powerMenuOpen || pwrMouse.containsMouse ? Theme.surface0 : Theme.panelBg
                        border.width: 1
                        border.color: Theme.borderSubtle

                        Text {
                            anchors.centerIn: parent
                            text: "⏻"
                            color: Theme.red
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                        }

                        MouseArea {
                            id: pwrMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.togglePowerMenu()
                        }
                    }
                }
            }
        }
    }
}
