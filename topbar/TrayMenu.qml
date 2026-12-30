pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

import "../theme"

/*
 * Context menu for a tray icon, drawn by the shell so it matches the
 * other popups instead of falling back to Qt's own menu.
 *
 * The entries still come from the application, over DBusMenu. A
 * submenu opens in place, with a row on top that leads back.
 */
Item {
    id: root

    // ============================================================
    // PUBLIC API
    // ============================================================

    property bool opened: false

    // Where to hang the menu, in the parent's coordinates.
    property real centerX: 0

    readonly property int maxHeight: 440

    // ============================================================
    // STATE
    // ============================================================

    /*
     * The tray item's menu, followed by each submenu entered. The last
     * one is on screen.
     */
    property var path: []

    readonly property bool inSubmenu: root.path.length > 1

    /*
     * Entries arrive from the application a moment after the menu is
     * asked for, so an empty list only means "gone" once there has
     * been something in it.
     */
    property bool loaded: false

    QsMenuOpener {
        id: opener

        menu: root.path[root.path.length - 1] ?? null
    }

    // Without separators that have nothing on one side of them.
    readonly property var entries: {
        const all = opener.children?.values ?? [];

        return all.filter((entry, i) => !entry.isSeparator || (i > 0 && i < all.length - 1 && !all[i - 1].isSeparator));
    }

    // Reserves the icon column only when some entry uses it.
    readonly property bool hasLeading: root.entries.some(entry => entry.icon !== "" || entry.buttonType !== QsMenuButtonType.None)

    onEntriesChanged: {
        if (root.entries.length > 0)
            root.loaded = true;
        else if (root.opened && root.loaded)
            root.close();
    }

    // ============================================================
    // OPEN / CLOSE
    // ============================================================

    function open(menu, centerX) {
        root.loaded = false;
        root.path = [menu];
        root.centerX = centerX;

        root.opened = true;
    }

    function close() {
        root.opened = false;
    }

    // A second right click on the same icon puts its menu away.
    function toggle(menu, centerX) {
        if (root.opened && root.path[0] === menu)
            root.close();
        else
            root.open(menu, centerX);
    }

    function goBack() {
        root.loaded = false;
        root.path = root.path.slice(0, -1);
    }

    function press(entry) {
        if (entry.hasChildren) {
            root.loaded = false;
            root.path = [...root.path, entry];

            return;
        }

        entry.triggered();

        root.close();
    }

    // ============================================================
    // GEOMETRY
    // ============================================================

    width: Math.max(170, Math.min(300, column.implicitWidth + 12))
    height: Math.min(root.maxHeight, column.implicitHeight + 12)

    x: Math.round(Math.max(8, Math.min(parent.width - width - 8, root.centerX - width / 2)))

    visible: panel.opacity > 0

    // Let go of the application's menu once it has faded out.
    onVisibleChanged: {
        if (!root.visible && !root.opened)
            root.path = [];
    }

    Rectangle {
        id: panel

        readonly property bool shown: root.opened && root.entries.length > 0

        width: parent.width
        height: parent.height

        y: panel.shown ? 0 : -6

        radius: 12

        color: Colors.panel

        border.width: 1
        border.color: Colors.surface

        opacity: panel.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 130

                easing.type: Easing.OutCubic
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: 160

                easing.type: Easing.OutCubic
            }
        }

        Flickable {
            anchors.fill: parent

            anchors.margins: 6

            clip: true

            contentHeight: column.implicitHeight

            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: column

                width: parent.width

                spacing: 2

                // =============================================
                // BACK, IN A SUBMENU
                // =============================================

                MenuRow {
                    visible: root.inSubmenu

                    label: root.path[root.path.length - 1]?.text ?? ""

                    glyph: "󰅁"

                    // The heading of what is below, so set apart from it.
                    dimmed: true

                    onClicked: root.goBack()
                }

                // =============================================
                // ENTRIES
                // =============================================

                Repeater {
                    model: root.entries

                    delegate: Item {
                        id: slot

                        required property var modelData

                        readonly property bool separator: slot.modelData?.isSeparator ?? false

                        Layout.fillWidth: true

                        implicitWidth: slot.separator ? 0 : row.implicitWidth
                        implicitHeight: slot.separator ? 9 : row.implicitHeight

                        Rectangle {
                            visible: slot.separator

                            anchors.verticalCenter: parent.verticalCenter

                            x: 8

                            width: parent.width - 16
                            height: 1

                            color: Colors.surface
                        }

                        MenuRow {
                            id: row

                            visible: !slot.separator

                            width: parent.width

                            label: slot.modelData?.text ?? ""

                            icon: slot.modelData?.icon ?? ""

                            glyph: {
                                if ((slot.modelData?.buttonType ?? QsMenuButtonType.None) === QsMenuButtonType.None || slot.modelData.checkState === Qt.Unchecked)
                                    return "";

                                return slot.modelData.buttonType === QsMenuButtonType.RadioButton ? "󰧞" : "󰄬";
                            }

                            indent: root.hasLeading

                            expandable: slot.modelData?.hasChildren ?? false

                            usable: slot.modelData?.enabled ?? false

                            onClicked: root.press(slot.modelData)
                        }
                    }
                }
            }
        }
    }

    // ============================================================
    // ROW
    // ============================================================

    component MenuRow: Rectangle {
        id: menuRow

        property string label: ""

        // An image, or a font glyph where there is none.
        property string icon: ""
        property string glyph: ""

        // Keeps the space for one even when this row has neither.
        property bool indent: false

        property bool expandable: false
        property bool usable: true
        property bool dimmed: false

        readonly property bool hovered: rowMouse.containsMouse && menuRow.usable

        signal clicked

        Layout.fillWidth: true

        implicitWidth: rowLayout.implicitWidth + 20
        implicitHeight: 32

        radius: 8

        color: menuRow.hovered ? Colors.surface : "transparent"

        opacity: menuRow.usable ? 1 : 0.4

        Behavior on color {
            ColorAnimation {
                duration: 100
            }
        }

        RowLayout {
            id: rowLayout

            anchors.fill: parent

            anchors.leftMargin: 10
            anchors.rightMargin: 10

            spacing: 8

            Item {
                visible: menuRow.indent || menuRow.icon !== "" || menuRow.glyph !== ""

                Layout.preferredWidth: 16
                Layout.preferredHeight: 16

                IconImage {
                    anchors.fill: parent

                    visible: menuRow.icon !== "" && menuRow.glyph === ""

                    source: menuRow.icon
                }

                Text {
                    anchors.centerIn: parent

                    text: menuRow.glyph

                    color: menuRow.dimmed ? Colors.subtext : Colors.accent

                    font.pixelSize: 15

                    textFormat: Text.PlainText
                }
            }

            Text {
                Layout.fillWidth: true

                text: menuRow.label

                color: menuRow.dimmed ? Colors.subtext : Colors.text

                font.family: Typography.ui
                font.pixelSize: Typography.sm

                elide: Text.ElideRight

                textFormat: Text.PlainText
            }

            Text {
                visible: menuRow.expandable

                text: "󰅂"

                color: Colors.subtext

                font.pixelSize: 15

                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: rowMouse

            anchors.fill: parent

            hoverEnabled: true

            enabled: menuRow.usable

            cursorShape: Qt.PointingHandCursor

            onClicked: menuRow.clicked()
        }
    }
}
