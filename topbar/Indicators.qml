import QtQuick

import "../theme"
import "../services"

/*
 * What is currently running, beside the clock: a screen recording and
 * the countdown timer. Takes no space while neither is.
 */
Row {
    id: root

    signal timerClicked

    spacing: 10

    // ============================================================
    // RECORDING
    // ============================================================

    Item {
        visible: Recorder.recording

        anchors.verticalCenter: parent.verticalCenter

        width: recordingRow.implicitWidth
        height: recordingRow.implicitHeight

        Row {
            id: recordingRow

            spacing: 5

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter

                width: 8
                height: 8

                radius: 4

                color: Colors.error
            }

            Text {
                // Gives way to the timer; there is only room for one.
                visible: !Countdown.running

                text: Recorder.label

                color: Colors.text

                font.family: Typography.ui
                font.pixelSize: Typography.sm

                // Even digit widths, so nothing shuffles as it counts.
                font.features: ({
                        "tnum": 1
                    })

                textFormat: Text.PlainText
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -6

            cursorShape: Qt.PointingHandCursor

            onClicked: Recorder.stop()
        }
    }

    // ============================================================
    // TIMER
    // ============================================================

    Item {
        visible: Countdown.running

        anchors.verticalCenter: parent.verticalCenter

        width: timerRow.implicitWidth
        height: timerRow.implicitHeight

        Row {
            id: timerRow

            spacing: 4

            Text {
                anchors.verticalCenter: parent.verticalCenter

                text: "󰔛"

                color: Colors.accent

                font.pixelSize: 13

                textFormat: Text.PlainText
            }

            Text {
                text: Countdown.label

                color: Colors.text

                font.family: Typography.ui
                font.pixelSize: Typography.sm

                font.features: ({
                        "tnum": 1
                    })

                textFormat: Text.PlainText
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4

            cursorShape: Qt.PointingHandCursor

            onClicked: root.timerClicked()
        }
    }
}
