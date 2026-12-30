import QtQuick
import "../theme"
import "../settings"
import "../services"
import "../shared/components"

IconButton {
    id: root

    /*
     * Reflects the control center's Do Not Disturb toggle, so the
     * toggle has a visible consequence in the bar.
     */
    iconText: Settings.dnd ? "󰂛" : "󰂚"
    iconColor: Settings.dnd ? Colors.subtext : Colors.text

    // Unread dot.
    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 4
        anchors.rightMargin: 4

        width: 7
        height: 7

        radius: 3.5

        color: Colors.accent

        // Cuts the dot out of the bell so the two stay distinct.
        border.width: 1
        border.color: Colors.panel

        visible: Notifications.unread > 0
    }
}
