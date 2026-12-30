pragma Singleton

import QtQuick

/*
 * The current day, as something bindings can depend on.
 *
 * A bare `new Date()` inside a binding is only evaluated once, so
 * anything built on it stays stuck on the day the shell started.
 * Read `today` instead and it re-evaluates when the day rolls over,
 * including after waking from suspend.
 */
Item {
    id: root

    property date today: startOfToday()

    function startOfToday() {
        const now = new Date();

        return new Date(now.getFullYear(), now.getMonth(), now.getDate());
    }

    Timer {
        interval: 1000
        running: true
        repeat: true

        onTriggered: {
            const current = root.startOfToday();

            // Only assign on a real change, so nothing re-evaluates
            // every second.
            if (current.getTime() !== root.today.getTime())
                root.today = current;
        }
    }
}
