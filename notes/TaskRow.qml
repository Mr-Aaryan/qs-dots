import QtQuick
import QtQuick.Layouts

import "../theme"
import "../services"

/*
 * One task, with a circle to tick it off. Shared by the panel and the
 * desktop note.
 */
Rectangle {
    id: root

    // ============================================================
    // PUBLIC API
    // ============================================================

    required property var task

    property bool selected: false

    // The desktop note only ticks things off.
    property bool editable: true

    property bool editing: false

    signal pressed
    signal editRequested
    signal editFinished

    // ============================================================
    // APPEARANCE
    // ============================================================

    readonly property string label: Tasks.describe(root.task)

    implicitHeight: Math.max(34, content.implicitHeight + 12)

    radius: 8

    color: root.editable && (root.selected || hover.hovered) ? Colors.surface : "transparent"

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent

        enabled: root.editable && !root.editing

        onClicked: root.pressed()

        onDoubleClicked: root.editRequested()
    }

    RowLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 8
        anchors.rightMargin: 8

        spacing: 9

        Text {
            Layout.alignment: Qt.AlignTop

            text: root.task.done ? "󰗠" : "󰄰"

            color: root.task.done || tick.containsMouse ? Colors.accent : Colors.subtext

            font.pixelSize: 17

            textFormat: Text.PlainText

            MouseArea {
                id: tick

                anchors.fill: parent

                // A comfortable target around a small circle.
                anchors.margins: -7

                hoverEnabled: true

                cursorShape: Qt.PointingHandCursor

                onClicked: Tasks.toggle(root.task.id)
            }
        }

        Text {
            visible: !root.editing

            Layout.fillWidth: true

            text: root.task.text

            color: root.task.done ? Colors.subtext : Colors.text

            font.family: Typography.ui
            font.pixelSize: Typography.sm
            font.strikeout: root.task.done

            wrapMode: Text.Wrap

            maximumLineCount: root.editable ? 6 : 2

            elide: Text.ElideRight

            textFormat: Text.PlainText
        }

        // ========================================================
        // EDIT
        // ========================================================

        TextInput {
            id: editor

            visible: root.editing

            Layout.fillWidth: true

            color: Colors.text
            selectionColor: Colors.accent
            selectedTextColor: Colors.base

            font.family: Typography.ui
            font.pixelSize: Typography.sm

            clip: true

            onVisibleChanged: {
                if (!editor.visible)
                    return;

                editor.text = root.task.text;

                editor.forceActiveFocus();
                editor.selectAll();
            }

            onAccepted: {
                /*
                 * Finished first: saving rebuilds the list, and this row
                 * with it.
                 */
                const id = root.task.id;
                const text = editor.text;

                root.editFinished();

                Tasks.edit(id, text);
            }

            Keys.onEscapePressed: root.editFinished()
        }

        // ========================================================
        // WHEN
        // ========================================================

        Text {
            visible: text !== "" && !root.editing

            text: root.label

            color: Tasks.now > 0 && Tasks.isLate(root.task) ? Colors.warning : Colors.subtext

            font.family: Typography.ui
            font.pixelSize: Typography.xs

            textFormat: Text.PlainText
        }

        Text {
            visible: root.editable && hover.hovered && !root.editing

            text: "󰅖"

            color: removeMouse.containsMouse ? Colors.error : Colors.subtext

            font.pixelSize: 14

            textFormat: Text.PlainText

            MouseArea {
                id: removeMouse

                anchors.fill: parent
                anchors.margins: -7

                hoverEnabled: true

                cursorShape: Qt.PointingHandCursor

                onClicked: Tasks.remove(root.task.id)
            }
        }
    }
}
