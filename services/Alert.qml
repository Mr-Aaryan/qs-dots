pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Alerts the user asked for: the timer and task reminders. They ring,
 * stay up until dealt with, and get through Do Not Disturb.
 */
Item {
    id: root

    /*
     * `actions` maps an id to a button label. `answer` is called with
     * the id of the one pressed, if any is.
     */
    function show(title, body, actions, answer) {
        const command = ["notify-send", "-u", "critical", "-a", "Quickshell"];

        for (const id in actions ?? {})
            command.push("-A", id + "=" + actions[id]);

        // After "--", so a text starting with a dash is not an option.
        command.push("--", title, body);

        sender.createObject(root, {
            command: command,
            answer: answer ?? null
        }).running = true;

        soundProcess.running = true;
    }

    // One each: with buttons, notify-send stays until it is answered.
    Component {
        id: sender

        Process {
            id: process

            property var answer: null

            stdout: StdioCollector {
                onStreamFinished: {
                    const id = this.text.trim();

                    if (id !== "" && process.answer)
                        process.answer(id);
                }
            }

            onExited: process.destroy(1000)
        }
    }

    Process {
        id: soundProcess

        command: ["paplay", Quickshell.env("HOME") + "/.config/quickshell/assets/sounds/timer.wav"]
    }
}
