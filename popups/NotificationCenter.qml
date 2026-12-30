import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"
import "../services"

Item {
    id: notificationCenter

    // ============================================================
    // PUBLIC API
    // ============================================================

    property bool opened: false

    onOpenedChanged: Notifications.viewing = notificationCenter.opened

    readonly property int panelWidth: 320
    readonly property int panelHeight: 420

    width: panelWidth
    height: panelHeight

    // ============================================================
    // OUR NOTIFICATION STORE
    // ============================================================

    /*
     * Mirrors the shared notification service. The server itself
     * lives there because only one may exist in the shell, and the
     * on-screen toasts read from the same store.
     */
    readonly property var notifications: Notifications.notifications

    // ============================================================
    // DATE HELPERS
    // ============================================================

    function startOfDay(date) {
        return new Date(date.getFullYear(), date.getMonth(), date.getDate());
    }

    function isSameDay(a, b) {
        return (a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate());
    }

    function isToday(date) {
        return isSameDay(date, DayTracker.today);
    }

    function isYesterday(date) {
        const yesterday = startOfDay(DayTracker.today);

        yesterday.setDate(yesterday.getDate() - 1);

        return isSameDay(date, yesterday);
    }

    function dateLabel(date) {
        if (isToday(date))
            return "Today";

        if (isYesterday(date))
            return "Yesterday";

        return Qt.formatDate(date, "MMM d");
    }

    // ============================================================
    // ROWS
    // ============================================================

    /*
     * One row per notification, with the day's label on the first of
     * each day. Flat, so the list only builds the rows on screen.
     */
    readonly property var rows: {
        let previous = "";

        return notificationCenter.notifications.map(entry => {
            const label = dateLabel(entry.timestamp);

            const row = {
                entry: entry,
                label: label !== previous ? label : ""
            };

            previous = label;

            return row;
        });
    }

    // ============================================================
    // DISMISS ONE
    // ============================================================

    function dismissNotification(entry) {
        Notifications.dismissNotification(entry);
    }

    // ============================================================
    // CLEAR ALL
    // ============================================================

    function clearAll() {
        Notifications.clearAll();
    }

    // ============================================================
    // OPEN / CLOSE
    // ============================================================

    function open() {
        opened = true;
    }

    function close() {
        opened = false;
    }

    function toggle() {
        if (opened)
            close();
        else
            open();
    }

    // ============================================================
    // SLIDE ANIMATION
    // ============================================================

    Item {
        id: revealArea

        anchors.fill: parent

        clip: true

        Item {
            id: animatedContent

            width: parent.width
            height: parent.height

            y: notificationCenter.opened ? 0 : -height

            opacity: notificationCenter.opened ? 1 : 0.85

            Behavior on y {
                NumberAnimation {
                    duration: 360
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }

            // ====================================================
            // PANEL
            // ====================================================

            Rectangle {
                id: panel

                anchors.fill: parent

                radius: 12

                color: Colors.panel

                border.width: 1
                border.color: Colors.surface

                // =================================================
                // CONTENT
                // =================================================

                ColumnLayout {
                    anchors.fill: parent

                    anchors.margins: 12

                    spacing: 8

                    // =============================================
                    // HEADER
                    // =============================================

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "Notifications"

                            color: Colors.text

                            font.family: Typography.ui

                            font.pixelSize: Typography.lg

                            font.bold: true

                            textFormat: Text.PlainText

                            Layout.fillWidth: true
                        }

                        // =========================================
                        // CLEAR ALL
                        // =========================================

                        Rectangle {
                            id: clearButton

                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30

                            radius: 7

                            color: clearMouse.containsMouse ? Colors.surface : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                }
                            }

                            Text {
                                anchors.centerIn: parent

                                text: "󰃢"

                                color: clearMouse.containsMouse ? Colors.text : Colors.subtext

                                font.pixelSize: 17

                                textFormat: Text.PlainText

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                    }
                                }
                            }

                            MouseArea {
                                id: clearMouse

                                anchors.fill: parent

                                hoverEnabled: true

                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    notificationCenter.clearAll();
                                }
                            }
                        }
                    }

                    // =============================================
                    // EMPTY STATE
                    // =============================================

                    Text {
                        visible: notificationCenter.notifications.length === 0

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        horizontalAlignment: Text.AlignHCenter

                        verticalAlignment: Text.AlignVCenter

                        text: "No notifications"

                        color: Colors.subtext

                        opacity: 0.6

                        font.family: Typography.ui

                        font.pixelSize: Typography.md

                        textFormat: Text.PlainText
                    }

                    // =============================================
                    // GROUPED NOTIFICATIONS
                    // =============================================

                    ListView {
                        id: notificationList

                        visible: notificationCenter.notifications.length > 0

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        clip: true

                        spacing: 6

                        model: notificationCenter.rows

                        delegate: Column {
                            id: row

                            required property var modelData

                            readonly property var entry: row.modelData.entry

                            /*
                             * The live notification while there is one,
                             * since apps update them in place, and the
                             * copy taken on arrival after that.
                             */
                            readonly property string appName: row.entry.notification?.appName ?? row.entry.appName
                            readonly property string summary: row.entry.notification?.summary ?? row.entry.summary
                            readonly property string body: row.entry.notification?.body ?? row.entry.body

                            property bool expanded: false

                            width: notificationList.width

                            spacing: 6

                            // =========================================
                            // DATE HEADER
                            // =========================================

                            Text {
                                visible: row.modelData.label !== ""

                                width: parent.width

                                text: row.modelData.label

                                color: Colors.subtext

                                font.family: Typography.ui
                                font.pixelSize: Typography.sm
                                font.bold: true

                                textFormat: Text.PlainText

                                topPadding: 2
                                bottomPadding: 2
                            }

                            // =========================================
                            // CARD
                            // =========================================

                            Rectangle {
                                width: parent.width
                                height: cardText.implicitHeight + 18

                                radius: 8

                                color: Colors.surface

                                MouseArea {
                                    anchors.fill: parent

                                    enabled: bodyText.truncated || row.expanded

                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                    onClicked: row.expanded = !row.expanded
                                }

                                ColumnLayout {
                                    id: cardText

                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    anchors.topMargin: 9

                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true

                                        spacing: 6

                                        Text {
                                            Layout.fillWidth: true

                                            text: row.appName

                                            color: Colors.accent

                                            font.family: Typography.ui
                                            font.pixelSize: Typography.xs

                                            elide: Text.ElideRight

                                            textFormat: Text.PlainText
                                        }

                                        Text {
                                            text: Qt.formatTime(row.entry.timestamp, "h:mm AP")

                                            color: Colors.subtext

                                            font.family: Typography.ui
                                            font.pixelSize: Typography.xs

                                            textFormat: Text.PlainText
                                        }

                                        // =========================
                                        // DISMISS
                                        // =========================

                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22

                                            radius: 6

                                            color: dismissMouse.containsMouse ? "#ef4444" : "transparent"

                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: 120
                                                }
                                            }

                                            Text {
                                                anchors.centerIn: parent

                                                text: "×"

                                                color: dismissMouse.containsMouse ? "#ffffff" : Colors.subtext

                                                font.family: Typography.ui
                                                font.pixelSize: 16

                                                textFormat: Text.PlainText
                                            }

                                            MouseArea {
                                                id: dismissMouse

                                                anchors.fill: parent

                                                hoverEnabled: true

                                                cursorShape: Qt.PointingHandCursor

                                                onClicked: {
                                                    notificationCenter.dismissNotification(row.entry);
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        visible: text !== ""

                                        Layout.fillWidth: true
                                        Layout.rightMargin: 4

                                        text: row.summary

                                        color: Colors.text

                                        font.family: Typography.ui
                                        font.pixelSize: Typography.sm
                                        font.weight: Typography.demiBold

                                        elide: Text.ElideRight
                                        maximumLineCount: row.expanded ? 6 : 1
                                        wrapMode: Text.Wrap

                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        id: bodyText

                                        visible: text !== ""

                                        Layout.fillWidth: true
                                        Layout.rightMargin: 4

                                        text: row.body

                                        color: Colors.bodyText

                                        font.family: Typography.ui
                                        font.pixelSize: Typography.xs

                                        elide: Text.ElideRight
                                        maximumLineCount: row.expanded ? 40 : 3
                                        wrapMode: Text.Wrap

                                        textFormat: Text.PlainText
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
