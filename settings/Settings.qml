pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io as Io

Io.FileView {
    id: root

    property string userName: "Mr-Aaryan"
    property string profileImage: ""

    /*
     * Do Not Disturb, toggled from the control center. Lives here
     * so the notification icon can reflect it too.
     */
    property bool dnd: false

    /*
     * Silences the on-screen popups for volume, brightness and
     * battery, except for a critical battery. Notifications are Do
     * Not Disturb's business.
     */
    property bool osdMuted: false

    // Today's tasks and the note, on the desktop.
    property bool stickyNote: true

    readonly property string settingsFile: Quickshell.env("HOME") + "/.config/quickshell/settings.json"

    path: root.settingsFile

    watchChanges: true

    onLoaded: {
        const settings = JSON.parse(root.text());
        root.userName = settings.userName ?? root.userName;
        root.profileImage = settings.profileImage ?? root.profileImage;
        root.dnd = settings.dnd ?? root.dnd;
        root.osdMuted = settings.osdMuted ?? root.osdMuted;
        root.stickyNote = settings.stickyNote ?? root.stickyNote;

        console.log("Settings loaded");
        console.log("Username:", root.userName);
        console.log("Profile:", root.profileImage);
    }

    onFileChanged: root.reload()

    function save() {
        root.setText(JSON.stringify({
            userName: root.userName,
            profileImage: root.profileImage,
            dnd: root.dnd,
            osdMuted: root.osdMuted,
            stickyNote: root.stickyNote
        }, null, 4));
    }

    function load() {
        root.reload();
    }

    Component.onCompleted: {
        load();
    }
}
