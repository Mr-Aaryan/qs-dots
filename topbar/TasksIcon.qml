import QtQuick

import "../theme"
import "../services"
import "../shared/components"

/*
 * How many tasks are left for today. Opens the list.
 */
Item {
    id: root

    readonly property int count: Tasks.open.length

    width: Math.max(24, row.implicitWidth + 8)
    height: 24

    HoverHandler {
        id: hover
    }

    Row {
        id: row

        anchors.centerIn: parent

        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter

            text: "󰗡"

            color: root.count > 0 ? Colors.text : Colors.subtext

            font.pixelSize: 14

            textFormat: Text.PlainText
        }

        Text {
            visible: root.count > 0

            anchors.verticalCenter: parent.verticalCenter

            text: root.count

            color: Colors.text

            font.family: Typography.ui
            font.pixelSize: Typography.xs

            textFormat: Text.PlainText
        }
    }

    MouseArea {
        anchors.fill: parent

        cursorShape: Qt.PointingHandCursor

        onClicked: Tasks.openRequested("today")
    }

    Tooltip {
        active: hover.hovered

        label: {
            const next = Tasks.next;

            if (next === null)
                return "Nothing left for today";

            // A long one would run off the side of the screen.
            const text = next.text.length > 40 ? next.text.slice(0, 39) + "…" : next.text;

            const when = Tasks.describe(next);

            return "Next: " + text + (when !== "" ? " • " + when : "");
        }
    }
}
