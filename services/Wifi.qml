pragma Singleton

import QtQuick
import Quickshell.Io

/*
 * Wi-Fi state for the whole shell, read through nmcli.
 *
 * The control center tile and the network center both read from here,
 * so there is one set of nmcli calls instead of one per panel, and
 * the two can never disagree.
 *
 * Everything arrives as one snapshot and is applied in one go. The
 * rows live in a ListModel that is edited in place, so a refresh only
 * touches what actually changed: no rebuilt delegates, no lost scroll
 * position, no flicker.
 */
Item {
    id: root

    // ============================================================
    // PUBLIC API
    // ============================================================

    /*
     * True while a panel showing Wi-Fi is open. Changes are only
     * followed live during that time.
     */
    property bool active: false

    property bool wifiEnabled: false
    property bool loading: true

    readonly property bool scanning: scanProcess.running || scanTimer.running

    property string connectedSsid: ""
    property string connectedDevice: ""
    property int connectedSignal: 0

    /*
     * Every network except the connected one. Roles: ssid, signal,
     * security, secured, saved, visible.
     */
    readonly property alias networks: networkModel

    property var savedNetworks: []

    ListModel {
        id: networkModel
    }

    function isSaved(ssid) {
        return root.savedNetworks.indexOf(ssid) !== -1;
    }

    // ============================================================
    // SNAPSHOT
    //
    // `--rescan no` matters: without it nmcli quietly runs a full
    // radio scan whenever the last one is over 30 seconds old, and
    // blocks for seconds until it finishes.
    //
    // The list comes first so that, after a slow scan, the radio
    // state printed at the end is the current one.
    // ============================================================

    readonly property string snapshotScript: 'nmcli -t -f IN-USE,SIGNAL,SECURITY,DEVICE,SSID device wifi list --rescan "$1"; echo ---; nmcli -t -f NAME,TYPE connection show; echo ---; nmcli -t -f WIFI radio'

    property bool refreshQueued: false

    Process {
        id: snapshotProcess

        command: ["sh", "-c", root.snapshotScript, "wifi", "no"]

        stdout: StdioCollector {
            onStreamFinished: root.applySnapshot(this.text)
        }

        onRunningChanged: {
            if (running || !root.refreshQueued)
                return;

            root.refreshQueued = false;

            Qt.callLater(root.refresh);
        }
    }

    function refresh() {
        // Never two at once; a request made meanwhile runs afterwards.
        if (snapshotProcess.running) {
            root.refreshQueued = true;

            return;
        }

        snapshotProcess.running = true;
    }

    // ============================================================
    // SCAN
    // ============================================================

    /*
     * Extra attempts while the radio warms up after being switched
     * on, when the first scans can come back empty.
     */
    property int scanRetries: 0

    Process {
        id: scanProcess

        stdout: StdioCollector {
            onStreamFinished: root.applySnapshot(this.text)
        }

        onRunningChanged: {
            if (running)
                return;

            const empty = networkModel.count === 0 && root.connectedSsid === "";

            if (root.wifiEnabled && empty && root.scanRetries > 0) {
                root.scanRetries -= 1;

                root.scanLater(1500);
            }
        }
    }

    Timer {
        id: scanTimer

        onTriggered: root.runScan("auto")
    }

    function runScan(mode) {
        if (!root.wifiEnabled || scanProcess.running)
            return;

        scanProcess.command = ["sh", "-c", root.snapshotScript, "wifi", mode];

        scanProcess.running = true;
    }

    // A real rescan. nmcli returns once the results are in.
    function scan() {
        scanTimer.stop();

        root.runScan("yes");
    }

    /*
     * Scans only if the last results are stale. Delayed so it never
     * competes with the panel's opening animation.
     */
    function scanLater(delay) {
        scanTimer.interval = delay;

        scanTimer.restart();
    }

    // ============================================================
    // LIVE CHANGES
    // ============================================================

    onActiveChanged: {
        if (!root.active) {
            monitorStop.restart();

            return;
        }

        monitorStop.stop();

        monitorProcess.running = true;

        root.refresh();
    }

    Process {
        id: monitorProcess

        command: ["nmcli", "monitor"]

        stdout: SplitParser {
            onRead: {
                if (!monitorDebounce.running)
                    monitorDebounce.start();
            }
        }

        // NetworkManager restarted, most likely.
        onRunningChanged: {
            if (!running && root.active)
                monitorRestart.restart();
        }
    }

    // One change prints several lines; read the result once.
    Timer {
        id: monitorDebounce

        interval: 250

        onTriggered: root.refresh()
    }

    Timer {
        id: monitorRestart

        interval: 1000

        onTriggered: {
            if (root.active)
                monitorProcess.running = true;
        }
    }

    // Outlives the hand-off from one panel to the other.
    Timer {
        id: monitorStop

        interval: 2000

        onTriggered: monitorProcess.running = false
    }

    // ============================================================
    // TOGGLE
    // ============================================================

    Process {
        id: toggleProcess

        onRunningChanged: {
            if (running)
                return;

            root.refresh();

            if (root.wifiEnabled) {
                root.scanRetries = 3;

                root.scanLater(1500);
            }
        }
    }

    function toggle() {
        if (toggleProcess.running)
            return;

        // Flip straight away; the refresh afterwards has the last word.
        root.wifiEnabled = !root.wifiEnabled;

        toggleProcess.command = ["nmcli", "radio", "wifi", root.wifiEnabled ? "on" : "off"];

        toggleProcess.running = true;
    }

    // ============================================================
    // PARSING
    // ============================================================

    // nmcli -t escapes ":" and "\" inside a value with a backslash.
    function splitFields(line) {
        const fields = [""];

        for (let i = 0; i < line.length; i++) {
            if (line[i] === "\\" && i + 1 < line.length)
                fields[fields.length - 1] += line[++i];
            else if (line[i] === ":")
                fields.push("");
            else
                fields[fields.length - 1] += line[i];
        }

        return fields;
    }

    function applySnapshot(text) {
        // Mid-toggle output describes a state that is already on its way out.
        if (toggleProcess.running)
            return;

        const sections = text.split("\n---\n");

        // An empty list leaves the first separator at the very start.
        if (text.startsWith("---\n"))
            sections.splice(0, 1, "", sections[0].substring(4));

        // Cut short, by a shutdown or a killed nmcli.
        if (sections.length < 3)
            return;

        const saved = [];

        for (const line of sections[1].split("\n")) {
            const fields = root.splitFields(line);

            if (fields.length >= 2 && fields[0] !== "" && (fields[1] === "802-11-wireless" || fields[1] === "wifi"))
                saved.push(fields[0]);
        }

        let current = null;

        const found = {};

        for (const line of sections[0].split("\n")) {
            const fields = root.splitFields(line);

            if (fields.length < 5 || fields[4] === "")
                continue;

            const network = {
                ssid: fields[4],
                signal: Number(fields[1]),
                security: fields[2],
                secured: fields[2] !== "" && fields[2] !== "--",
                saved: saved.indexOf(fields[4]) !== -1,
                visible: true
            };

            if (fields[0] === "*")
                current = {
                    ssid: fields[4],
                    signal: network.signal,
                    device: fields[3]
                };

            // One row per name, showing its strongest access point.
            if (!found[network.ssid] || found[network.ssid].signal < network.signal)
                found[network.ssid] = network;
        }

        // Saved networks that are out of range.
        for (const ssid of saved) {
            if (!found[ssid])
                found[ssid] = {
                    ssid: ssid,
                    signal: 0,
                    security: "saved",
                    secured: true,
                    saved: true,
                    visible: false
                };
        }

        if (current)
            delete found[current.ssid];

        /*
         * In range first, then by signal bars rather than the exact
         * percentage, so rows do not trade places under the pointer
         * every time a reading wobbles by a point.
         */
        const rows = Object.values(found).sort((a, b) => {
            if (a.visible !== b.visible)
                return a.visible ? -1 : 1;

            return Math.floor(b.signal / 20) - Math.floor(a.signal / 20) || a.ssid.localeCompare(b.ssid);
        });

        root.savedNetworks = saved;
        root.wifiEnabled = sections[2].trim().toLowerCase() === "enabled";
        root.connectedSsid = current ? current.ssid : "";
        root.connectedSignal = current ? current.signal : 0;
        root.connectedDevice = current ? current.device : "";

        root.syncModel(rows);

        root.loading = false;
    }

    // Edits the model into shape instead of replacing it.
    function syncModel(rows) {
        const wanted = new Set(rows.map(row => row.ssid));

        for (let i = networkModel.count - 1; i >= 0; i--) {
            if (!wanted.has(networkModel.get(i).ssid))
                networkModel.remove(i);
        }

        for (let i = 0; i < rows.length; i++) {
            const row = rows[i];

            let from = i;

            while (from < networkModel.count && networkModel.get(from).ssid !== row.ssid)
                from++;

            if (from === networkModel.count) {
                networkModel.insert(i, row);

                continue;
            }

            if (from !== i)
                networkModel.move(from, i, 1);

            const existing = networkModel.get(i);

            for (const role in row) {
                if (existing[role] !== row[role])
                    networkModel.setProperty(i, role, row[role]);
            }
        }
    }

    Component.onCompleted: root.refresh()
}
