import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../singletons"

PanelWindow {
    id: powerWindow
    visible: Services.powerMenuOpen
    color: "transparent"

    implicitWidth: 480
    implicitHeight: 190

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-powermenu"
    WlrLayershell.keyboardFocus: Services.powerMenuOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    onVisibleChanged: {
        if (visible) {
            Qt.callLater(() => powerRect.forceActiveFocus());
        }
    }

    Rectangle {
        id: powerRect
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.overlayBg
        border.width: 2
        border.color: Theme.red

        Keys.onEscapePressed: Services.powerMenuOpen = false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "System Power"
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeTitle
                    font.bold: true
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "Esc to cancel"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                Repeater {
                    model: [
                        { label: "Lock",     icon: "", color: Theme.blue,   cmd: ["hyprlock"] },
                        { label: "Suspend",  icon: "", color: Theme.mauve,  cmd: ["systemctl", "suspend"] },
                        { label: "Logout",   icon: "󰍃", color: Theme.yellow, cmd: ["hyprctl", "dispatch", "exit"] },
                        { label: "Reboot",   icon: "󰜉", color: Theme.peach,  cmd: ["systemctl", "reboot"] },
                        { label: "Shutdown", icon: "⏻", color: Theme.red,    cmd: ["systemctl", "poweroff"] }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radiusMedium
                        color: btnMouse.containsMouse ? Theme.surface1 : Theme.surface0
                        border.width: 1
                        border.color: btnMouse.containsMouse ? modelData.color : Theme.borderSubtle

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.icon
                                color: modelData.color
                                font.family: Theme.fontFamily
                                font.pixelSize: 24
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.label
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Services.powerMenuOpen = false;
                                Services.runDetached(modelData.cmd);
                            }
                        }
                    }
                }
            }
        }
    }
}
