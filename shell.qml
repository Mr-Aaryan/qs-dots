//@ pragma UseQApplication

/*
 * QApplication mode, rather than the lighter QGuiApplication default.
 *
 * The tray draws its own menus now, so nothing depends on this for
 * those, but it also decides which file dialog Qt opens for the
 * profile picture.
 *
 * Has to live in the root QML file, above the imports.
 */

import QtQuick
import Quickshell
import "./topbar"
import "./osd"
import "./launcher"
import "./session"
import "./notes"

ShellRoot {
    id: root

    TopBar {}

    Osd {}

    NotificationToast {}

    AppLauncher {}

    PowerMenu {}

    NotesPanel {}

    Sticky {}
}
