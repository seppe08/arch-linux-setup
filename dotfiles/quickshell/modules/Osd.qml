import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../singletons"

PanelWindow {
    id: osdWindow
    visible: Services.osdVisible
    color: "transparent"

    anchors {
        bottom: true
    }
    margins {
        bottom: 48
    }
    implicitWidth: 260
    implicitHeight: 56

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    readonly property bool isBrightness: Services.osdKind === "brightness"
    readonly property int pctValue: isBrightness
        ? Services.brightnessPercent
        : (Services.audioMuted ? 0 : Math.min(100, Services.volumePercent))

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.overlayBg
        border.width: 2
        border.color: isBrightness ? Theme.yellow : Theme.blue

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            Text {
                text: isBrightness ? "" : (Services.audioMuted ? "" : "")
                color: isBrightness ? Theme.yellow : (Services.audioMuted ? Theme.subtext : Theme.blue)
                font.family: Theme.fontFamily
                font.pixelSize: 18
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 8
                radius: 4
                color: Theme.surface1

                Rectangle {
                    height: parent.height
                    width: parent.width * (Math.max(0, Math.min(100, osdWindow.pctValue)) / 100.0)
                    radius: 4
                    color: isBrightness ? Theme.yellow : (Services.audioMuted ? Theme.subtext : Theme.blue)

                    Behavior on width {
                        NumberAnimation { duration: 100 }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 42
                horizontalAlignment: Text.AlignRight
                text: (!isBrightness && Services.audioMuted) ? "Mute" : (osdWindow.pctValue + "%")
                color: Theme.text
                font.family: Theme.fontFamily
                font.weight: Theme.fontWeight
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
            }
        }
    }
}
