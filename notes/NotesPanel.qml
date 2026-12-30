pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

import "../theme"
import "../services"
import "../settings"

/*
 * To-dos and the sticky note, in one panel over everything. Its own
 * window for the same reasons as the launcher: it needs the keyboard.
 *
 * Bound on the Hyprland side as "quickshell:notes".
 */
PanelWindow {
    id: panel

    // ============================================================
    // STATE
    // ============================================================

    property bool opened: false

    // Kept mapped through the close animation. See AppLauncher.
    property bool mapped: false

    // "today", "notes" or "finished".
    property string tab: "today"

    // Every task in the order it is listed.
    readonly property var rows: [...Tasks.open, ...Tasks.finished, ...Tasks.later]

    // Row the arrow keys are on, or -1 while typing.
    property int selectedIndex: -1

    property int editingId: -1

    // ============================================================
    // WINDOW
    // ============================================================

    visible: panel.mapped

    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay

    WlrLayershell.keyboardFocus: panel.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ============================================================
    // OPEN / CLOSE
    // ============================================================

    function open(tab) {
        panel.selectedIndex = -1;
        panel.editingId = -1;

        panel.tab = tab;

        unmapTimer.stop();

        panel.mapped = true;
        panel.opened = true;

        focusTimer.restart();
    }

    // A half-typed task stays in the field for next time.
    function close() {
        StickyNote.flush();

        panel.opened = false;

        focusTimer.stop();
        unmapTimer.restart();
    }

    function showTab(tab) {
        panel.tab = tab;
        panel.selectedIndex = -1;
        panel.editingId = -1;

        panel.focusTab();
    }

    function focusTab() {
        if (panel.tab === "notes")
            noteEdit.forceActiveFocus();
        else if (panel.tab === "finished")
            history.forceActiveFocus();
        else
            taskInput.forceActiveFocus();
    }

    // The compositor hands focus over a round trip after mapping.
    Timer {
        id: focusTimer

        interval: 60

        onTriggered: panel.focusTab()
    }

    Timer {
        id: unmapTimer

        interval: 220

        onTriggered: panel.mapped = false
    }

    Connections {
        target: Tasks

        function onOpenRequested(tab) {
            panel.open(tab);
        }
    }

    // ============================================================
    // KEYBOARD
    // ============================================================

    function select(index) {
        // Above the first row is the field.
        if (index < 0 || panel.rows.length === 0) {
            panel.selectedIndex = -1;

            taskInput.forceActiveFocus();

            return;
        }

        panel.selectedIndex = Math.min(index, panel.rows.length - 1);

        keys.forceActiveFocus();

        const row = repeater.itemAt(panel.selectedIndex);

        if (!row)
            return;

        // Scrolled just far enough to be in view.
        list.contentY = Math.max(0, Math.min(row.y, Math.max(list.contentY, row.y + row.height - list.height)));
    }

    /*
     * The task moves when it is ticked off or removed; the selection
     * stays where it was, on whatever took its place.
     */
    function afterChange() {
        panel.select(panel.selectedIndex);
    }

    Item {
        id: keys

        readonly property var task: panel.rows[panel.selectedIndex] ?? null

        Keys.onPressed: event => {
            event.accepted = true;

            if (event.key === Qt.Key_Escape)
                panel.close();
            else if (event.key === Qt.Key_Tab)
                panel.showTab("notes");
            else if (event.key === Qt.Key_Up)
                panel.select(panel.selectedIndex - 1);
            else if (event.key === Qt.Key_Down)
                panel.select(panel.selectedIndex + 1);
            else if (event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier))
                Tasks.undo();
            else if (keys.task && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
                Tasks.toggle(keys.task.id);

                panel.afterChange();
            } else if (keys.task && event.key === Qt.Key_Delete) {
                Tasks.remove(keys.task.id);

                panel.afterChange();
            } else if (keys.task && event.key === Qt.Key_F2)
                panel.editingId = keys.task.id;
            else if (event.text.length > 0 && event.text.charCodeAt(0) > 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                // Typing goes to the field from anywhere.
                panel.select(-1);

                taskInput.insert(taskInput.length, event.text);
            } else
                event.accepted = false;
        }
    }

    // ============================================================
    // SCRIM
    // ============================================================

    Rectangle {
        anchors.fill: parent

        color: Qt.rgba(0, 0, 0, 0.28)

        opacity: panel.opened ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 160

                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent

            onClicked: panel.close()
        }
    }

    // ============================================================
    // CARD
    // ============================================================

    Rectangle {
        id: card

        anchors.centerIn: parent

        width: Math.min(620, parent.width - 40)
        height: Math.min(520, parent.height - 80)

        radius: 16

        color: Colors.panel

        border.width: 1
        border.color: Qt.lighter(Colors.surface, 1.1)

        opacity: panel.opened ? 1 : 0

        scale: panel.opened ? 1 : 0.97

        Behavior on opacity {
            NumberAnimation {
                duration: 160

                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 180

                easing.type: Easing.OutCubic
            }
        }

        // Clicks inside are not clicks on the scrim.
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent

            anchors.margins: 16

            spacing: 12

            // ====================================================
            // HEADER
            // ====================================================

            RowLayout {
                Layout.fillWidth: true

                spacing: 6

                TabButton {
                    label: "Today"

                    name: "today"
                }

                TabButton {
                    label: "Notes"

                    name: "notes"
                }

                TabButton {
                    label: "Finished"

                    name: "finished"
                }

                Item {
                    Layout.fillWidth: true
                }

                // Shows or hides the note on the desktop.
                Rectangle {
                    Layout.preferredWidth: stickyLabel.implicitWidth + 20
                    Layout.preferredHeight: 30

                    radius: 8

                    color: stickyMouse.containsMouse ? Colors.surface : "transparent"

                    Text {
                        id: stickyLabel

                        anchors.centerIn: parent

                        text: Settings.stickyNote ? "On desktop" : "Not on desktop"

                        color: Settings.stickyNote ? Colors.accent : Colors.subtext

                        font.family: Typography.ui
                        font.pixelSize: Typography.xs

                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: stickyMouse

                        anchors.fill: parent

                        hoverEnabled: true

                        cursorShape: Qt.PointingHandCursor

                        onClicked: {
                            Settings.stickyNote = !Settings.stickyNote;

                            Settings.save();
                        }
                    }
                }
            }

            // ====================================================
            // TODAY
            // ====================================================

            Rectangle {
                visible: panel.tab === "today"

                Layout.fillWidth: true
                Layout.preferredHeight: 42

                radius: 10

                color: Colors.surface

                border.width: taskInput.activeFocus ? 1 : 0
                border.color: Colors.accent

                RowLayout {
                    anchors.fill: parent

                    anchors.leftMargin: 14
                    anchors.rightMargin: 14

                    spacing: 10

                    TextInput {
                        id: taskInput

                        Layout.fillWidth: true

                        color: Colors.text
                        selectionColor: Colors.accent
                        selectedTextColor: Colors.base

                        font.family: Typography.ui
                        font.pixelSize: Typography.md

                        clip: true

                        onAccepted: {
                            Tasks.add(taskInput.text);

                            taskInput.text = "";
                        }

                        Keys.onEscapePressed: panel.close()
                        Keys.onTabPressed: panel.showTab("notes")
                        Keys.onDownPressed: panel.select(0)

                        // With nothing typed there is nothing else to undo.
                        Keys.onPressed: event => {
                            if (taskInput.text === "" && event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier)) {
                                Tasks.undo();

                                event.accepted = true;
                            }
                        }

                        Text {
                            visible: taskInput.text === ""

                            text: "Add a task, like “call Ram 5pm”"

                            color: Colors.subtext

                            opacity: 0.7

                            font: taskInput.font

                            textFormat: Text.PlainText
                        }
                    }

                    // How the date in it was understood.
                    Text {
                        visible: text !== ""

                        text: Tasks.preview(taskInput.text)

                        color: Colors.accent

                        font.family: Typography.ui
                        font.pixelSize: Typography.xs

                        textFormat: Text.PlainText
                    }
                }
            }

            Flickable {
                id: list

                visible: panel.tab === "today"

                Layout.fillWidth: true
                Layout.fillHeight: true

                clip: true

                contentHeight: column.implicitHeight

                boundsBehavior: Flickable.StopAtBounds

                Text {
                    visible: Tasks.ready && panel.rows.length === 0

                    width: list.width
                    height: list.height

                    text: "Nothing to do. Type something above."

                    color: Colors.subtext

                    font.family: Typography.ui
                    font.pixelSize: Typography.sm

                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter

                    textFormat: Text.PlainText
                }

                Column {
                    id: column

                    width: list.width

                    spacing: 2

                    Repeater {
                        id: repeater

                        model: panel.rows

                        delegate: Column {
                            id: slot

                            required property var modelData
                            required property int index

                            // On the first row of its section.
                            readonly property string heading: {
                                if (Tasks.finished.length > 0 && slot.index === Tasks.open.length)
                                    return "Done";

                                if (Tasks.later.length > 0 && slot.index === Tasks.open.length + Tasks.finished.length)
                                    return "Later";

                                return "";
                            }

                            width: column.width

                            Text {
                                visible: slot.heading !== ""

                                text: slot.heading

                                color: Colors.subtext

                                font.family: Typography.ui
                                font.pixelSize: Typography.xs
                                font.bold: true

                                leftPadding: 8
                                topPadding: 12
                                bottomPadding: 4

                                textFormat: Text.PlainText
                            }

                            TaskRow {
                                width: parent.width

                                task: slot.modelData

                                selected: panel.selectedIndex === slot.index

                                editing: panel.editingId === slot.modelData.id

                                onPressed: panel.select(slot.index)

                                onEditRequested: panel.editingId = slot.modelData.id

                                onEditFinished: {
                                    panel.editingId = -1;

                                    panel.select(slot.index);
                                }
                            }
                        }
                    }
                }
            }

            // ====================================================
            // NOTES
            // ====================================================

            Flickable {
                id: noteScroll

                visible: panel.tab === "notes"

                Layout.fillWidth: true
                Layout.fillHeight: true

                clip: true

                contentWidth: width
                contentHeight: noteEdit.height

                boundsBehavior: Flickable.StopAtBounds

                // Keeps the line being typed in view.
                function follow(cursor) {
                    if (noteScroll.contentY > cursor.y)
                        noteScroll.contentY = cursor.y;
                    else if (noteScroll.contentY + noteScroll.height < cursor.y + cursor.height)
                        noteScroll.contentY = cursor.y + cursor.height - noteScroll.height;
                }

                TextEdit {
                    id: noteEdit

                    width: noteScroll.width

                    // Fills the page, so a click below the text lands in it.
                    height: Math.max(noteScroll.height, implicitHeight)

                    padding: 6

                    color: Colors.text
                    selectionColor: Colors.accent
                    selectedTextColor: Colors.base

                    font.family: Typography.ui
                    font.pixelSize: Typography.md

                    wrapMode: TextEdit.Wrap

                    textFormat: TextEdit.PlainText

                    selectByMouse: true

                    readOnly: !StickyNote.ready

                    onTextChanged: StickyNote.edit(noteEdit.text)

                    onCursorRectangleChanged: noteScroll.follow(noteEdit.cursorRectangle)

                    Keys.onEscapePressed: panel.close()

                    /*
                     * Tab belongs to the text here; Shift+Tab goes back
                     * to the list.
                     */
                    Keys.onBacktabPressed: panel.showTab("today")

                    // Changed from outside, or read for the first time.
                    Connections {
                        target: StickyNote

                        function onTextChanged() {
                            if (noteEdit.text === StickyNote.text)
                                return;

                            const cursor = noteEdit.cursorPosition;

                            noteEdit.text = StickyNote.text;

                            noteEdit.cursorPosition = Math.min(cursor, noteEdit.length);
                        }
                    }

                    Component.onCompleted: noteEdit.text = StickyNote.text

                    Text {
                        visible: noteEdit.length === 0

                        x: noteEdit.padding
                        y: noteEdit.padding

                        text: "Anything you want to keep in sight. Saved as you type."

                        color: Colors.subtext

                        opacity: 0.7

                        font: noteEdit.font

                        textFormat: Text.PlainText
                    }
                }
            }

            // ====================================================
            // FINISHED
            // ====================================================

            ListView {
                id: history

                visible: panel.tab === "finished"

                Layout.fillWidth: true
                Layout.fillHeight: true

                clip: true

                spacing: 2

                boundsBehavior: Flickable.StopAtBounds

                model: Tasks.history

                Keys.onPressed: event => {
                    event.accepted = true;

                    if (event.key === Qt.Key_Escape)
                        panel.close();
                    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                        panel.showTab("today");
                    else if (event.key === Qt.Key_Down)
                        history.contentY = Math.max(history.originY, Math.min(history.contentY + 60, history.originY + history.contentHeight - history.height));
                    else if (event.key === Qt.Key_Up)
                        history.contentY = Math.max(history.originY, history.contentY - 60);
                    else
                        event.accepted = false;
                }

                delegate: Column {
                    id: entry

                    required property var modelData

                    width: history.width

                    Text {
                        visible: entry.modelData.heading !== ""

                        text: entry.modelData.heading

                        color: Colors.subtext

                        font.family: Typography.ui
                        font.pixelSize: Typography.xs
                        font.bold: true

                        leftPadding: 8
                        topPadding: 10
                        bottomPadding: 4

                        textFormat: Text.PlainText
                    }

                    RowLayout {
                        x: 8

                        width: parent.width - 16
                        height: Math.max(30, implicitHeight + 8)

                        spacing: 9

                        Text {
                            text: "󰗠"

                            color: Colors.accent

                            font.pixelSize: 17

                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true

                            text: entry.modelData.text

                            color: Colors.text

                            font.family: Typography.ui
                            font.pixelSize: Typography.sm

                            wrapMode: Text.Wrap

                            textFormat: Text.PlainText
                        }
                    }
                }

                Text {
                    visible: history.count === 0

                    anchors.centerIn: parent

                    text: "Nothing finished yet."

                    color: Colors.subtext

                    font.family: Typography.ui
                    font.pixelSize: Typography.sm

                    textFormat: Text.PlainText
                }
            }
        }
    }

    // ============================================================
    // TAB BUTTON
    // ============================================================

    component TabButton: Rectangle {
        id: tabButton

        property string label: ""
        property string name: ""

        readonly property bool active: panel.tab === tabButton.name

        Layout.preferredWidth: tabLabel.implicitWidth + 28
        Layout.preferredHeight: 32

        radius: 9

        color: tabButton.active || tabMouse.containsMouse ? Colors.surface : "transparent"

        Text {
            id: tabLabel

            anchors.centerIn: parent

            text: tabButton.label

            color: tabButton.active ? Colors.text : Colors.subtext

            font.family: Typography.ui
            font.pixelSize: Typography.sm

            textFormat: Text.PlainText
        }

        MouseArea {
            id: tabMouse

            anchors.fill: parent

            hoverEnabled: true

            cursorShape: Qt.PointingHandCursor

            onClicked: panel.showTab(tabButton.name)
        }
    }

    // ============================================================
    // SHORTCUT
    //
    //   hl.bind(mainMod .. " + N", hl.dsp.global("quickshell:notes"))
    // ============================================================

    GlobalShortcut {
        appid: "quickshell"
        name: "notes"

        description: "Toggle the to-do and notes panel"

        onPressed: {
            if (panel.opened)
                panel.close();
            else
                panel.open("today");
        }
    }
}
