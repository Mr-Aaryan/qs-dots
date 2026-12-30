pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Where the shell keeps data it collects as it is used: pinned
 * clipboard entries and launcher usage. Outside the config folder, so
 * none of it can end up in the dotfiles repository.
 */
Item {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/quickshell"

    readonly property string pinsDir: root.dir + "/pins"

    // Private: pins can hold anything that was ever copied.
    Process {
        running: true

        command: ["mkdir", "-p", "-m", "700", root.dir, root.pinsDir]
    }
}
