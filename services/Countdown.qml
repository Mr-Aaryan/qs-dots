pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/*
 * The countdown timer, shared by the control center that starts it
 * and the bar that shows it.
 *
 * Counts towards a fixed end time rather than down from a number, so
 * it stays right across a suspend.
 */
Item {
    id: root

    property real endsAt: 0

    // Seconds.
    property int remaining: 0

    readonly property bool running: root.remaining > 0

    readonly property string label: {
        const hours = Math.floor(root.remaining / 3600);
        const minutes = Math.floor(root.remaining / 60) % 60;
        const seconds = root.remaining % 60;

        const pad = value => (value < 10 ? "0" : "") + value;

        return hours > 0 ? hours + ":" + pad(minutes) + ":" + pad(seconds) : minutes + ":" + pad(seconds);
    }

    function start(seconds) {
        if (seconds <= 0)
            return;

        root.endsAt = Date.now() + seconds * 1000;
        root.remaining = seconds;
    }

    function cancel() {
        root.remaining = 0;
    }

    Timer {
        // Twice a second, so no displayed second is ever skipped.
        interval: 500
        repeat: true

        running: root.running

        onTriggered: {
            root.remaining = Math.max(0, Math.ceil((root.endsAt - Date.now()) / 1000));

            if (root.remaining === 0) {
                notifyProcess.running = true;
                soundProcess.running = true;
            }
        }
    }

    /*
     * The app name is what lets this through Do Not Disturb. See
     * Notifications.
     */
    Process {
        id: notifyProcess

        command: ["notify-send", "-u", "critical", "-a", "Quickshell", "Timer", "Time's up"]
    }

    Process {
        id: soundProcess

        command: ["paplay", Quickshell.env("HOME") + "/.config/quickshell/assets/sounds/timer.wav"]
    }
}
