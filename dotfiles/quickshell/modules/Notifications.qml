import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "../singletons"

Scope {
    // Reusable notification card shared by floating toasts and the notification panel
    component NotificationCard: Rectangle {
        id: card
        required property Notification notification
        property bool isToast: false
        signal closeRequested()

        readonly property bool isCritical: notification.urgency === NotificationUrgency.Critical
        readonly property string iconSource: Quickshell.iconPath(notification.appIcon ?? "", true)

        implicitHeight: cardCol.implicitHeight + 20
        radius: Theme.radiusMedium
        color: isToast ? Theme.overlayBg : Theme.surface0
        border.width: isCritical ? 2 : 1
        border.color: isCritical ? Theme.red : (isToast ? Theme.borderStrong : Theme.borderSubtle)

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                IconImage {
                    visible: card.iconSource !== ""
                    implicitSize: 18
                    source: card.iconSource
                    mipmap: true
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: notification.appName || "Notification"
                    color: card.isCritical ? Theme.red : Theme.blue
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                }

                Text {
                    text: "✕"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.closeRequested()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: notification.summary || ""
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeNormal
                font.bold: true
                visible: text !== ""
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                maximumLineCount: card.isToast ? 4 : 10
                elide: Text.ElideRight
                text: notification.body || ""
                color: Theme.subtext
                font.family: Theme.fontFamily
                font.weight: Theme.fontWeight
                font.pixelSize: Theme.fontSizeSmall
                visible: text !== ""
            }

            // Quick jump button for Arch Agent failure alerts
            Rectangle {
                visible: (notification.appName || "") === "Arch Agent"
                implicitHeight: 26
                implicitWidth: agOpenTxt.implicitWidth + 16
                radius: Theme.radiusSmall
                color: agOpenM.containsMouse ? Theme.lavender : Theme.blue

                Text {
                    id: agOpenTxt
                    anchors.centerIn: parent
                    text: "󰚩 Inspect with Agent"
                    color: Theme.base
                    font.family: Theme.fontFamily
                    font.weight: Font.Bold
                    font.pixelSize: Theme.fontSizeSmall
                }

                MouseArea {
                    id: agOpenM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.isToast) {
                            Services.dismissToast(card.notification.id);
                        }
                        Services.notificationsOpen = false;
                        Services.agentOpen = true;
                    }
                }
            }

            // Notification Action Buttons (when provided by the sending app)
            Flow {
                Layout.fillWidth: true
                spacing: 6
                visible: notification.actions.length > 0

                Repeater {
                    model: notification.actions

                    delegate: Rectangle {
                        required property NotificationAction modelData
                        implicitHeight: 26
                        implicitWidth: actTxt.implicitWidth + 16
                        radius: Theme.radiusSmall
                        color: actMouse.containsMouse ? Theme.blue : Theme.surface1

                        Text {
                            id: actTxt
                            anchors.centerIn: parent
                            text: modelData.text
                            color: actMouse.containsMouse ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            id: actMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                modelData.invoke();
                                if (card.isToast) {
                                    Services.dismissToast(card.notification.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 1. Floating Notification Toasts (top-right)
    PanelWindow {
        id: toastWindow
        readonly property var activeToasts: {
            const tracked = Services.notificationServer.trackedNotifications.values;
            const out = [];
            for (let i = 0; i < tracked.length; i++) {
                if (Services.toastIds.indexOf(tracked[i].id) !== -1) {
                    out.push(tracked[i]);
                }
            }
            return out;
        }

        visible: activeToasts.length > 0 && !Services.notificationsOpen
        color: "transparent"

        anchors {
            top: true
            right: true
        }
        margins {
            top: 56
            right: 12
        }
        implicitWidth: 380
        implicitHeight: Math.min(520, toastCol.implicitHeight + 8)

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-toasts"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        ColumnLayout {
            id: toastCol
            width: parent.width
            spacing: 8

            Repeater {
                model: toastWindow.activeToasts

                delegate: NotificationCard {
                    required property var modelData
                    Layout.fillWidth: true
                    notification: modelData
                    isToast: true
                    onCloseRequested: Services.dismissToast(modelData.id)

                    Timer {
                        interval: 5000
                        running: modelData.urgency !== NotificationUrgency.Critical
                        repeat: false
                        onTriggered: Services.dismissToast(modelData.id)
                    }
                }
            }
        }
    }

    // 2. Notification Panel Drawer (toggled via Super+N or bell icon)
    PanelWindow {
        id: drawerWindow
        visible: Services.notificationsOpen
        color: "transparent"

        anchors {
            top: true
            right: true
        }
        margins {
            top: 56
            right: 12
        }
        implicitWidth: 400
        implicitHeight: 520

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-notifications"
        WlrLayershell.keyboardFocus: Services.notificationsOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        onVisibleChanged: {
            if (visible) {
                Qt.callLater(() => notifRect.forceActiveFocus());
            }
        }

        Rectangle {
            id: notifRect
            anchors.fill: parent
            radius: Theme.radiusLarge
            color: Theme.overlayBg
            border.width: 2
            border.color: Theme.blue

            Keys.onEscapePressed: Services.notificationsOpen = false

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "Notifications"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLarge
                        font.bold: true
                    }

                    Item { Layout.fillWidth: true }

                    // DND Toggle
                    Rectangle {
                        implicitHeight: 28
                        implicitWidth: dndTxt.implicitWidth + 16
                        radius: Theme.radiusSmall
                        color: Services.doNotDisturb ? Theme.mauve : Theme.surface0

                        Text {
                            id: dndTxt
                            anchors.centerIn: parent
                            text: Services.doNotDisturb ? "DND On" : "DND Off"
                            color: Services.doNotDisturb ? Theme.base : Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: Services.doNotDisturb
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.doNotDisturb = !Services.doNotDisturb
                        }
                    }

                    // Clear All
                    Rectangle {
                        implicitHeight: 28
                        implicitWidth: clrTxt.implicitWidth + 16
                        radius: Theme.radiusSmall
                        color: Theme.surface0

                        Text {
                            id: clrTxt
                            anchors.centerIn: parent
                            text: "Clear"
                            color: Theme.red
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.clearAllNotifications()
                        }
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentHeight: notifCol.implicitHeight

                    ColumnLayout {
                        id: notifCol
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: Services.notificationServer.trackedNotifications

                            delegate: NotificationCard {
                                required property var modelData
                                Layout.fillWidth: true
                                notification: modelData
                                isToast: false
                                onCloseRequested: modelData.dismiss()
                            }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: Services.notificationServer.trackedNotifications.values.length === 0
                    text: "No notifications"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeNormal
                }
            }
        }
    }
}
