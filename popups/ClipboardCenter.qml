pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../theme"
import "../services"

Item {
    id: clipboardCenter

    property bool opened: false
    readonly property int panelWidth: 320
    readonly property int panelHeight: 420

    property string searchText: ""
    property var clipboardItems: []

    /*
     * Raw `cliphist list` output from the last refresh. When a refresh
     * returns the same output the model is left untouched, so reopening
     * the popup does not rebuild every delegate.
     */
    property string lastListOutput: ""

    /*
     * Set of entry ids whose image has been decoded to disk. Kept
     * outside the model on purpose: replacing the model for every
     * decoded image rebuilt the whole list and reset the selection.
     */
    property var readyImages: ({})
    property var pendingReadyImages: ({})

    /*
     * Id of the entry currently being copied, and the id of the
     * entry that was just copied successfully. The latter drives
     * the "Copied" badge in the list.
     */
    property string pendingCopyId: ""
    property string copiedId: ""

    width: panelWidth
    height: panelHeight

    // ============================================================
    // CLIPBOARD HISTORY
    // ============================================================

    Process {
        id: listProcess

        command: ["cliphist", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                clipboardCenter.parseClipboardList(this.text);
            }
        }
    }

    function refresh() {
        listProcess.running = false;
        listProcess.running = true;
    }

    function parseClipboardList(output) {
        if (output === lastListOutput)
            return;

        lastListOutput = output;

        const lines = output.split("\n");
        const items = [];

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];

            if (line.trim() === "")
                continue;

            const separator = line.indexOf("\t");

            if (separator === -1)
                continue;

            const id = line.substring(0, separator);
            const text = line.substring(separator + 1);

            // Example:
            //
            // [[ binary data 324 KiB png 494x404 ]]
            //
            const imageMatch = text.match(/^\[\[\s*binary data\s+.*?\s+([a-zA-Z0-9]+)\s+(\d+)x(\d+)\s*\]\]$/);

            const isImage = imageMatch !== null;

            let extension = "";
            let imageWidth = 0;
            let imageHeight = 0;

            if (isImage) {
                extension = imageMatch[1].toLowerCase();
                imageWidth = Number(imageMatch[2]);
                imageHeight = Number(imageMatch[3]);
            }

            items.push({
                id: id,
                text: text,
                rawLine: line,
                isImage: isImage,
                extension: extension,
                imageWidth: imageWidth,
                imageHeight: imageHeight,
                imagePath: isImage ? "/tmp/quickshell-clipboard-" + id + "." + extension : ""
            });
        }

        clipboardItems = items;

        prepareImages();

        Qt.callLater(restoreSelection);
    }

    // ============================================================
    // IMAGE DECODING
    // ============================================================

    /*
     * A single shell process walks every image entry, newest first.
     * Entries already decoded by an earlier run are reused from /tmp,
     * so only new images ever hit `cliphist decode`. The id of each
     * image that is available on disk is printed on its own line.
     */
    Process {
        id: decodeProcess

        stdout: SplitParser {
            onRead: data => clipboardCenter.markImageReady(data.trim())
        }
    }

    function prepareImages() {
        const args = [];

        for (let i = 0; i < clipboardItems.length; i++) {
            const item = clipboardItems[i];

            if (item.isImage)
                args.push(item.rawLine, item.imagePath, item.id);
        }

        decodeProcess.running = false;

        if (args.length === 0)
            return;

        decodeProcess.command = ["sh", "-c", "while [ $# -ge 3 ]; do " + "raw=$1; out=$2; id=$3; shift 3; " + "if [ ! -s \"$out\" ]; then " + "printf '%s\\n' \"$raw\" | cliphist decode > \"$out.tmp\" " + "&& file --mime-type -b \"$out.tmp\" | grep -q '^image/' " + "&& mv \"$out.tmp\" \"$out\" " + "|| { rm -f \"$out.tmp\"; continue; }; " + "fi; " + "printf '%s\\n' \"$id\"; " + "done", "clipboard-images"].concat(args);

        decodeProcess.running = true;
    }

    /*
     * Ready ids arrive one per line; they are batched and applied once
     * per event-loop turn so a burst of cached images costs a single
     * property update.
     */
    function markImageReady(id) {
        if (id === "")
            return;

        pendingReadyImages[id] = true;

        Qt.callLater(flushReadyImages);
    }

    function flushReadyImages() {
        readyImages = Object.assign({}, readyImages, pendingReadyImages);
        pendingReadyImages = {};
    }

    // ============================================================
    // SEARCH
    // ============================================================

    property var filteredItems: {
        const query = searchText.trim().toLowerCase();

        /*
         * Copying a pin puts it back in the history. The pin already
         * shows it, so leave that one out. A text cut short in the
         * preview could be a different one with the same start, so
         * those always stay.
         */
        const pinnedTexts = new Set(pins.filter(pin => !pin.isImage && !pin.text.endsWith("…")).map(pin => pin.text));

        const items = [...pins, ...clipboardItems.filter(item => !pinnedTexts.has(item.text))];

        if (query === "")
            return items;

        return items.filter(item => {
            return item.text.toLowerCase().includes(query);
        });
    }

    // ============================================================
    // SELECTION
    // ============================================================

    /*
     * Where the selection goes back to after an entry is pinned or
     * removed, or -1 for the usual place.
     */
    property int resumeIndex: -1

    /*
     * The usual place is the newest entry, below any pins, so opening
     * and pressing Enter still pastes the last thing copied. While
     * searching it is simply the first match.
     */
    function restoreSelection() {
        const count = clipboardList.count;

        let index = resumeIndex;

        if (index === -1 && searchText.trim() === "")
            index = filteredItems.findIndex(item => !item.pinned);

        clipboardList.currentIndex = count === 0 ? -1 : Math.max(0, Math.min(index, count - 1));

        if (count > 0)
            clipboardList.positionViewAtIndex(clipboardList.currentIndex, ListView.Contain);

        resumeIndex = -1;
    }

    // ============================================================
    // PINS
    //
    // A pin is a file of its own, because cliphist drops old entries
    // and a pin has to outlive that. Pinning moves an entry out of the
    // history and unpinning puts it back at the top.
    // ============================================================

    /*
     * Shaped like the history entries, with `pinned` set and the
     * content in `file`.
     */
    property var pins: []

    FileView {
        id: pinsFile

        path: Storage.dir + "/pins.json"

        // Absent until something is pinned.
        printErrors: false

        onLoaded: {
            try {
                clipboardCenter.pins = JSON.parse(pinsFile.text());
            } catch (error) {
                clipboardCenter.pins = [];
            }
        }

        Component.onCompleted: pinsFile.reload()
    }

    function setPins(pins) {
        clipboardCenter.pins = pins;

        pinsFile.setText(JSON.stringify(pins, null, 4));
    }

    /*
     * One change at a time. `finish` only runs if the command worked,
     * so an entry is never dropped from the list while it still
     * exists, or the other way round.
     */
    property var finish: null

    Process {
        id: editProcess

        onExited: function (exitCode) {
            const finish = clipboardCenter.finish;

            clipboardCenter.finish = null;

            if (exitCode === 0)
                finish();
            else
                console.log("Clipboard edit failed, exit code:", exitCode);

            clipboardCenter.refresh();

            Qt.callLater(clipboardCenter.restoreSelection);
        }
    }

    function edit(command, finish) {
        if (editProcess.running)
            return;

        resumeIndex = clipboardList.currentIndex;

        clipboardCenter.finish = finish;

        editProcess.command = ["sh", "-c", ...command];

        editProcess.running = true;
    }

    function togglePin(item) {
        if (!item)
            return;

        if (item.pinned) {
            edit(['cliphist store < "$1" && rm -f "$1"', "unpin", item.file], () => {
                setPins(pins.filter(pin => pin.id !== item.id));
            });

            return;
        }

        const stamp = Date.now();

        const file = Storage.pinsDir + "/" + stamp + (item.isImage ? "." + item.extension : ".txt");

        // Leaves the history only once the copy is safely on disk.
        edit(['umask 077; mkdir -p "$3" && printf "%s\\n" "$1" | cliphist decode > "$2.tmp" && [ -s "$2.tmp" ] && mv "$2.tmp" "$2" && printf "%s\\n" "$1" | cliphist delete', "pin", item.rawLine, file, Storage.pinsDir], () => {
            const pin = Object.assign({}, item, {
                id: "pin-" + stamp,
                pinned: true,
                file: file,
                imagePath: item.isImage ? file : "",
                rawLine: ""
            });

            setPins([pin, ...pins]);
        });
    }

    function removeItem(item) {
        if (!item)
            return;

        if (item.pinned) {
            edit(['rm -f "$1"', "remove", item.file], () => {
                setPins(pins.filter(pin => pin.id !== item.id));
            });

            return;
        }

        edit(['printf "%s\\n" "$1" | cliphist delete && { [ -z "$2" ] || rm -f "$2"; }', "remove", item.rawLine, item.imagePath], () => {});
    }

    function currentItem() {
        return filteredItems[clipboardList.currentIndex] ?? null;
    }

    // Shared by the list and the search field.
    function handleEditKey(event) {
        if (event.key === Qt.Key_Delete) {
            removeItem(currentItem());

            event.accepted = true;
        } else if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
            togglePin(currentItem());

            event.accepted = true;
        }
    }

    /*
     * Whenever the search results change, reset keyboard selection
     * to the first result.
     */
    onSearchTextChanged: {
        Qt.callLater(restoreSelection);
    }

    // ============================================================
    // COPY SELECTED ITEM
    // ============================================================

    Process {
        id: copyProcess

        running: false

        onExited: function (exitCode) {
            if (exitCode === 0) {
                /*
                 * Show the "Copied" badge for a moment before the
                 * popup disappears, otherwise a successful copy is
                 * indistinguishable from the popup simply closing.
                 */
                clipboardCenter.copiedId = clipboardCenter.pendingCopyId;

                copyFeedbackTimer.restart();
            } else {
                console.log("Clipboard copy failed, exit code:", exitCode);

                clipboardCenter.pendingCopyId = "";
            }
        }
    }

    Timer {
        id: copyFeedbackTimer

        interval: 550
        repeat: false

        onTriggered: {
            clipboardCenter.close();
        }
    }

    function copyItem(item) {
        if (!item)
            return;

        if (copyProcess.running || clipboardCenter.copiedId !== "")
            return;

        clipboardCenter.pendingCopyId = item.id;

        if (item.pinned)
            copyProcess.command = ["sh", "-c", 'wl-copy < "$1"', "clipboard-copy", item.file];
        else
            copyProcess.command = ["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "clipboard-copy", item.rawLine];

        copyProcess.running = true;
    }

    function copyCurrent() {
        const index = clipboardList.currentIndex;

        if (index >= 0 && index < filteredItems.length)
            copyItem(filteredItems[index]);
    }

    // ============================================================
    // WIPE CLIPBOARD HISTORY
    // ============================================================

    Process {
        id: wipeProcess

        running: false

        onRunningChanged: if (!running) {
            clipboardCenter.clipboardItems = [];
            clipboardCenter.lastListOutput = "";
            clipboardCenter.readyImages = {};
            clipboardCenter.searchText = "";
            searchInput.text = "";
            clipboardList.currentIndex = -1;

            /*
             * Refresh after wiping so the UI reflects the
             * actual cliphist database.
             */
            clipboardCenter.refresh();
        }
    }

    function wipeClipboard() {
        decodeProcess.running = false;

        wipeProcess.command = ["sh", "-c", "cliphist wipe; rm -f /tmp/quickshell-clipboard-*"];
        wipeProcess.running = true;
    }

    // ============================================================
    // OPEN / CLOSE
    // ============================================================

    function open() {
        searchText = "";
        searchInput.text = "";

        clipboardList.positionViewAtBeginning();

        restoreSelection();

        refresh();

        opened = true;

        /*
         * Keyboard focus starts on the list with the newest entry
         * selected. Typing still searches: printable keys pressed in
         * the list are forwarded to the search field.
         */
        clipboardList.forceActiveFocus();
        listFocusTimer.restart();
    }

    function close() {
        opened = false;

        searchText = "";
        searchInput.text = "";

        searchInput.focus = false;
        clipboardList.focus = false;

        clipboardList.currentIndex = -1;

        copyFeedbackTimer.stop();

        copiedId = "";
        pendingCopyId = "";
    }

    function toggle() {
        if (opened)
            close();
        else
            open();
    }

    Timer {
        id: listFocusTimer

        interval: 80
        repeat: false

        /*
         * Re-assert focus once the focus grab has handed the window
         * keyboard focus, unless the user already moved it.
         */
        onTriggered: {
            if (clipboardCenter.opened && !searchInput.activeFocus)
                clipboardList.forceActiveFocus();
        }
    }

    // ============================================================
    // SLIDE ANIMATION
    // ============================================================

    // Small icon button on a row.
    component RowButton: Rectangle {
        id: rowButton

        property string icon: ""

        property color hoverColor: Colors.accent

        signal clicked

        Layout.preferredWidth: 24
        Layout.preferredHeight: 24

        radius: 7

        color: buttonMouse.containsMouse ? rowButton.hoverColor : Colors.base

        Text {
            anchors.centerIn: parent

            text: rowButton.icon

            color: buttonMouse.containsMouse ? Colors.base : Colors.subtext

            font.pixelSize: 14

            textFormat: Text.PlainText
        }

        MouseArea {
            id: buttonMouse

            anchors.fill: parent

            hoverEnabled: true

            cursorShape: Qt.PointingHandCursor

            onClicked: rowButton.clicked()
        }
    }

    Item {
        id: revealArea

        anchors.fill: parent

        clip: true

        Item {
            id: animatedContent

            width: parent.width
            height: parent.height

            y: clipboardCenter.opened ? 0 : -height

            opacity: clipboardCenter.opened ? 1 : 0.85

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

            Rectangle {
                id: panel

                anchors.fill: parent

                radius: 12

                color: Colors.panel

                border.width: 1
                border.color: Colors.surface

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12

                    spacing: 8

                    // =================================================
                    // HEADER
                    // =================================================

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: "Clipboard"

                            color: Colors.text

                            font.family: Typography.ui
                            font.pixelSize: Typography.lg
                            font.bold: true

                            Layout.fillWidth: true

                            textFormat: Text.PlainText
                        }

                        // ---------------------------------------------
                        // WIPE BUTTON
                        // ---------------------------------------------

                        Rectangle {
                            id: wipeButton

                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30

                            radius: 7

                            color: wipeMouse.containsMouse ? Colors.surface : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                }
                            }

                            Text {
                                anchors.centerIn: parent

                                text: "󰃢"

                                color: wipeMouse.containsMouse ? Colors.text : Colors.subtext

                                font.pixelSize: 17

                                textFormat: Text.PlainText

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                    }
                                }
                            }

                            MouseArea {
                                id: wipeMouse

                                anchors.fill: parent

                                hoverEnabled: true

                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    clipboardCenter.wipeClipboard();
                                }
                            }
                        }
                    }

                    // =================================================
                    // SEARCH
                    // =================================================

                    Rectangle {
                        id: searchBox

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        radius: 8

                        color: Colors.surface

                        border.width: searchInput.activeFocus ? 1 : 0
                        border.color: Colors.accent

                        RowLayout {
                            anchors.fill: parent

                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            spacing: 8

                            Text {
                                text: "󰍉"

                                color: Colors.subtext

                                font.pixelSize: 16

                                textFormat: Text.PlainText
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                TextInput {
                                    id: searchInput

                                    anchors.fill: parent

                                    color: Colors.text
                                    selectionColor: Colors.accent

                                    font.family: Typography.ui
                                    font.pixelSize: Typography.sm

                                    clip: true

                                    verticalAlignment: TextInput.AlignVCenter

                                    onTextChanged: {
                                        clipboardCenter.searchText = text;
                                    }

                                    /*
                                     * Down from the search field moves
                                     * keyboard focus into the clipboard list.
                                     */
                                    Keys.onDownPressed: {
                                        if (clipboardList.count > 0) {
                                            clipboardList.currentIndex = 0;
                                            clipboardList.forceActiveFocus();
                                            clipboardList.positionViewAtIndex(clipboardList.currentIndex, ListView.Contain);
                                        }
                                    }

                                    Keys.onReturnPressed: clipboardCenter.copyCurrent()
                                    Keys.onEnterPressed: clipboardCenter.copyCurrent()

                                    // Delete edits the search text until the cursor is at its end.
                                    Keys.onPressed: event => {
                                        if (event.key !== Qt.Key_Delete || searchInput.cursorPosition === searchInput.length)
                                            clipboardCenter.handleEditKey(event);
                                    }

                                    Keys.onEscapePressed: {
                                        clipboardCenter.close();
                                    }
                                }

                                Text {
                                    anchors.fill: parent

                                    visible: searchInput.text.length === 0 && !searchInput.activeFocus

                                    text: "Search clipboard..."

                                    color: Colors.subtext
                                    opacity: 0.5

                                    font.family: Typography.ui
                                    font.pixelSize: Typography.sm

                                    verticalAlignment: Text.AlignVCenter

                                    textFormat: Text.PlainText

                                    MouseArea {
                                        anchors.fill: parent

                                        onClicked: {
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent

                            onClicked: {
                                searchInput.forceActiveFocus();
                            }
                        }
                    }

                    // =================================================
                    // EMPTY STATE
                    // =================================================

                    Text {
                        visible: clipboardCenter.filteredItems.length === 0

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter

                        text: clipboardCenter.clipboardItems.length === 0 ? "No clipboard history" : "No results"

                        color: Colors.subtext

                        font.family: Typography.ui
                        font.pixelSize: Typography.md

                        opacity: 0.6

                        textFormat: Text.PlainText
                    }

                    // =================================================
                    // CLIPBOARD LIST
                    // =================================================

                    ListView {
                        id: clipboardList

                        visible: clipboardCenter.filteredItems.length > 0

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        clip: true

                        spacing: 6

                        model: clipboardCenter.filteredItems

                        /*
                         * Allow the ListView itself to receive keyboard
                         * focus.
                         */
                        focus: clipboardCenter.opened

                        /*
                         * UP — from the first entry, move to the
                         * search field.
                         */
                        Keys.onUpPressed: {
                            if (currentIndex > 0) {
                                currentIndex--;

                                positionViewAtIndex(currentIndex, ListView.Contain);
                            } else {
                                searchInput.forceActiveFocus();
                            }
                        }

                        /*
                         * Typing while the list has focus goes to the
                         * search field, so search works without having
                         * to move focus there first.
                         */
                        Keys.onPressed: event => {
                            clipboardCenter.handleEditKey(event);

                            if (event.accepted)
                                return;

                            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                                return;

                            if (event.key === Qt.Key_Backspace) {
                                searchInput.forceActiveFocus();
                                searchInput.remove(searchInput.text.length - 1, searchInput.text.length);
                                event.accepted = true;
                            } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
                                searchInput.forceActiveFocus();
                                searchInput.insert(searchInput.text.length, event.text);
                                event.accepted = true;
                            }
                        }

                        /*
                         * DOWN
                         */
                        Keys.onDownPressed: {
                            if (currentIndex < count - 1) {
                                currentIndex++;

                                positionViewAtIndex(currentIndex, ListView.Contain);
                            }
                        }

                        /*
                         * ENTER
                         */
                        Keys.onReturnPressed: clipboardCenter.copyCurrent()

                        /*
                         * Numpad Enter / alternate Enter event.
                         */
                        Keys.onEnterPressed: clipboardCenter.copyCurrent()

                        /*
                         * ESCAPE
                         */
                        Keys.onEscapePressed: {
                            clipboardCenter.close();
                        }

                        delegate: Rectangle {
                            id: clipboardDelegate

                            required property var modelData
                            required property int index

                            readonly property bool pinned: modelData.pinned === true

                            // A pinned image is its own file, always there.
                            readonly property bool imageReady: modelData.isImage && (pinned || clipboardCenter.readyImages[modelData.id] === true)

                            width: clipboardList.width

                            height: clipboardDelegate.modelData.isImage ? 100 : 54

                            radius: 8

                            /*
                             * Keyboard-selected item and hovered item
                             * share the same highlight.
                             */
                            color: clipboardList.currentIndex === index || rowHover.hovered ? Colors.surface : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }

                            RowLayout {
                                anchors.fill: parent

                                anchors.leftMargin: 8
                                anchors.rightMargin: 8

                                spacing: 10

                                // =====================================
                                // NUMBER
                                // =====================================

                                Rectangle {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26

                                    radius: 6

                                    color: Colors.surface

                                    Text {
                                        anchors.centerIn: parent

                                        // Numbered from the newest entry, not counting pins.
                                        text: clipboardDelegate.pinned ? "󰐃" : `${clipboardDelegate.index + 1 - clipboardCenter.filteredItems.findIndex(item => !item.pinned)}`

                                        color: clipboardDelegate.pinned ? Colors.accent : Colors.subtext

                                        font.family: Typography.ui
                                        font.pixelSize: Typography.xs
                                        font.bold: true

                                        textFormat: Text.PlainText
                                    }
                                }

                                // =====================================
                                // IMAGE PREVIEW
                                // =====================================

                                Rectangle {
                                    visible: clipboardDelegate.modelData.isImage

                                    Layout.preferredWidth: 82
                                    Layout.preferredHeight: 82

                                    radius: 6

                                    color: Colors.base

                                    clip: true

                                    Image {
                                        id: previewImage

                                        anchors.fill: parent
                                        anchors.margins: 2

                                        visible: clipboardDelegate.imageReady

                                        source: clipboardDelegate.imageReady ? "file://" + clipboardDelegate.modelData.imagePath : ""

                                        fillMode: Image.PreserveAspectFit

                                        // Shown at 78px. Full size would cost megabytes a row.
                                        sourceSize.width: 160
                                        sourceSize.height: 160

                                        asynchronous: true
                                        cache: false
                                    }

                                    Text {
                                        anchors.centerIn: parent

                                        visible: !clipboardDelegate.imageReady || previewImage.status !== Image.Ready

                                        text: "󰋩"

                                        color: Colors.subtext

                                        font.pixelSize: 24

                                        opacity: 0.5

                                        textFormat: Text.PlainText
                                    }
                                }

                                // =====================================
                                // NORMAL TEXT
                                // =====================================

                                Text {
                                    visible: !clipboardDelegate.modelData.isImage

                                    Layout.fillWidth: true

                                    text: clipboardDelegate.modelData.text

                                    color: Colors.text

                                    font.family: Typography.ui
                                    font.pixelSize: Typography.sm

                                    maximumLineCount: 2

                                    wrapMode: Text.WordWrap
                                    elide: Text.ElideRight

                                    textFormat: Text.PlainText
                                }

                                // =====================================
                                // IMAGE INFORMATION
                                // =====================================

                                ColumnLayout {
                                    visible: clipboardDelegate.modelData.isImage

                                    Layout.fillWidth: true

                                    spacing: 2

                                    Text {
                                        Layout.fillWidth: true

                                        elide: Text.ElideRight

                                        text: "Image"

                                        color: Colors.text

                                        font.family: Typography.ui
                                        font.pixelSize: Typography.sm
                                        font.bold: true

                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        Layout.fillWidth: true

                                        elide: Text.ElideRight

                                        text: clipboardDelegate.modelData.imageWidth + "x" + clipboardDelegate.modelData.imageHeight + "  " + clipboardDelegate.modelData.extension.toUpperCase()

                                        color: Colors.subtext

                                        font.family: Typography.ui
                                        font.pixelSize: Typography.xs

                                        textFormat: Text.PlainText
                                    }
                                }

                                // =====================================
                                // PIN / DELETE
                                // =====================================

                                RowLayout {
                                    visible: rowHover.hovered && !copiedBadge.visible

                                    spacing: 4

                                    RowButton {
                                        icon: clipboardDelegate.pinned ? "󰐄" : "󰐃"

                                        onClicked: {
                                            clipboardList.currentIndex = clipboardDelegate.index;

                                            clipboardCenter.togglePin(clipboardDelegate.modelData);
                                        }
                                    }

                                    RowButton {
                                        icon: "󰩺"

                                        hoverColor: Colors.error

                                        onClicked: {
                                            clipboardList.currentIndex = clipboardDelegate.index;

                                            clipboardCenter.removeItem(clipboardDelegate.modelData);
                                        }
                                    }
                                }

                                // =====================================
                                // COPIED BADGE
                                // =====================================

                                Rectangle {
                                    id: copiedBadge

                                    visible: clipboardCenter.copiedId === clipboardDelegate.modelData.id

                                    Layout.preferredWidth: copiedLabel.implicitWidth + 16
                                    Layout.preferredHeight: 30

                                    radius: 7

                                    color: Colors.accent

                                    Text {
                                        id: copiedLabel

                                        anchors.centerIn: parent

                                        text: "󰄬 Copied"

                                        color: Colors.base

                                        font.family: Typography.mono
                                        font.pixelSize: Typography.xs

                                        textFormat: Text.PlainText
                                    }
                                }
                            }

                            // =============================================
                            // ROW HOVER + COPY
                            //
                            // Clicking anywhere in the row copies it. This
                            // sits under the row so the buttons get their
                            // own clicks, and hover comes from a handler,
                            // which moving onto a button does not end.
                            // =============================================

                            HoverHandler {
                                id: rowHover
                            }

                            MouseArea {
                                id: clipboardMouse

                                anchors.fill: parent

                                z: -1

                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    /*
                                     * Keep keyboard selection synchronized
                                     * with mouse selection.
                                     */
                                    clipboardList.currentIndex = clipboardDelegate.index;

                                    clipboardList.forceActiveFocus();

                                    clipboardCenter.copyItem(clipboardDelegate.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
