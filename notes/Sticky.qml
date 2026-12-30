pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

import "../theme"
import "../services"
import "../settings"

/*
 * Today's tasks and the note, on the desktop behind all windows.
 *
 * The window covers the screen but only the card takes the mouse. That
 * way the card can be dragged inside it: a window that moves while it
 * is being dragged shakes, as the pointer's position is relative to it.
 */
PanelWindow {
    id: sticky

    // How much fits before it becomes a list of its own.
    readonly property int maxTasks: 8

    visible: Settings.stickyNote && Tasks.ready && Tasks.memory !== null

    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Bottom

    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        item: card
    }

    Item {
        id: area

        anchors.fill: parent

        Rectangle {
            id: card

            // Where it was dragged to, or the top right corner.
            readonly property var place: Tasks.memory?.sticky ?? null

            /*
             * Kept on screen, in case the place was saved on a larger
             * one or the card has grown since.
             */
            function settle() {
                if (area.width <= 0 || drag.active)
                    return;

                const x = card.place ? card.place.x : area.width;
                const y = card.place ? card.place.y : 44;

                card.x = Math.max(16, Math.min(x, area.width - card.width - 16));
                card.y = Math.max(16, Math.min(y, area.height - card.height - 16));
            }

            onPlaceChanged: card.settle()
            onHeightChanged: card.settle()

            Connections {
                target: area

                function onWidthChanged() {
                    card.settle();
                }

                function onHeightChanged() {
                    card.settle();
                }
            }

            Component.onCompleted: card.settle()

            width: 290
            height: column.implicitHeight + 24

            radius: 14

            color: Colors.panel

            border.width: 1
            border.color: Colors.surface

            ColumnLayout {
                id: column

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12

                spacing: 4

                // =============================================
                // HEADER
                // =============================================

                Item {
                    Layout.fillWidth: true

                    implicitHeight: 24

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        text: Qt.formatDate(DayTracker.today, "dddd, MMM d")

                        color: Colors.accent

                        font.family: Typography.ui
                        font.pixelSize: Typography.sm
                        font.bold: true

                        textFormat: Text.PlainText
                    }

                    HoverHandler {
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    }

                    DragHandler {
                        id: drag

                        target: card

                        xAxis.minimum: 16
                        xAxis.maximum: area.width - card.width - 16

                        yAxis.minimum: 16
                        yAxis.maximum: area.height - card.height - 16

                        onActiveChanged: {
                            if (!drag.active)
                                Tasks.saveState({
                                    sticky: {
                                        x: Math.round(card.x),
                                        y: Math.round(card.y)
                                    }
                                });
                        }
                    }
                }

                // =============================================
                // TASKS
                // =============================================

                Repeater {
                    model: Tasks.open.slice(0, sticky.maxTasks)

                    delegate: TaskRow {
                        required property var modelData

                        Layout.fillWidth: true

                        task: modelData

                        editable: false
                    }
                }

                Text {
                    visible: text !== ""

                    Layout.fillWidth: true
                    Layout.leftMargin: 8

                    text: {
                        if (Tasks.open.length === 0)
                            return "Nothing left for today";

                        const more = Tasks.open.length - sticky.maxTasks;

                        return more > 0 ? "and " + more + " more" : "";
                    }

                    color: Colors.subtext

                    font.family: Typography.ui
                    font.pixelSize: Typography.xs

                    textFormat: Text.PlainText

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4

                        cursorShape: Qt.PointingHandCursor

                        onClicked: Tasks.openRequested("today")
                    }
                }

                // =============================================
                // NOTE
                // =============================================

                Rectangle {
                    visible: note.text !== ""

                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    Layout.topMargin: 6
                    Layout.bottomMargin: 6

                    color: Colors.surface
                }

                Text {
                    id: note

                    visible: text !== ""

                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.bottomMargin: 4

                    text: StickyNote.text.trim()

                    color: Colors.bodyText

                    font.family: Typography.ui
                    font.pixelSize: Typography.sm

                    wrapMode: Text.Wrap

                    maximumLineCount: 12

                    elide: Text.ElideRight

                    textFormat: Text.PlainText

                    MouseArea {
                        anchors.fill: parent

                        cursorShape: Qt.PointingHandCursor

                        onClicked: Tasks.openRequested("notes")
                    }
                }
            }
        }
    }
}
