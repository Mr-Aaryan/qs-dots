pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/*
 * The free-text note, ~/Notes/sticky.md. Saved shortly after typing
 * stops, and read again whenever something else changes the file.
 */
Item {
    id: root

    readonly property string file: Quickshell.env("HOME") + "/Notes/sticky.md"

    // Nothing is written before the file has been read.
    property bool ready: false

    property string text: ""

    function edit(text) {
        if (!root.ready || text === root.text)
            return;

        root.text = text;

        saveTimer.restart();
    }

    // Now rather than in a moment.
    function flush() {
        if (!saveTimer.running)
            return;

        saveTimer.stop();

        root.save();
    }

    // See Tasks.recentWrites.
    property var recentWrites: []

    Timer {
        id: forgetWrites

        interval: 2000

        onTriggered: root.recentWrites = []
    }

    function save() {
        root.recentWrites = [...root.recentWrites, root.text];

        forgetWrites.restart();

        noteFile.setText(root.text);
    }

    Timer {
        id: saveTimer

        interval: 400

        onTriggered: root.save()
    }

    Component.onDestruction: root.flush()

    Process {
        running: true

        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")" && touch "$1"', "prepare", root.file]

        onExited: {
            noteFile.path = root.file;

            noteFile.reload();
        }
    }

    FileView {
        id: noteFile

        watchChanges: true

        onFileChanged: noteFile.reload()

        onLoaded: {
            const content = noteFile.text();

            // What is being typed wins over what was on disk.
            if (saveTimer.running || root.recentWrites.includes(content))
                return;

            root.text = content;
            root.ready = true;
        }
    }
}
