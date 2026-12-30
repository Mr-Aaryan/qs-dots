pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Screen recording through wf-recorder, or wl-screenrec if that is
 * what is installed. Records what the speakers play, never the
 * microphone.
 */
Item {
    id: root

    // True from the moment frames are being written.
    property bool recording: false

    // Also covers picking an area, before anything is recorded.
    readonly property bool busy: startDelay.running || recordProcess.running

    property real startedAt: 0
    property int elapsed: 0

    property string file: ""

    readonly property string label: Math.floor(root.elapsed / 60) + ":" + (root.elapsed % 60 < 10 ? "0" : "") + root.elapsed % 60

    /*
     * Prints "recording" right before handing over to the recorder,
     * which replaces the shell so that it receives the stop signal
     * itself.
     *
     * Sizes are rounded down to even numbers and the colour format is
     * fixed, because H.264 players and upload sites reject the rest.
     */
    readonly property string script: `
mode=$1
out=$2

tool=$(command -v wf-recorder || command -v wl-screenrec) || { echo missing; exit 0; }

geo=""

if [ "$mode" = area ]; then
    picked=$(slurp -f "%x %y %w %h") || exit 0
    set -- $picked
    [ "$3" -ge 16 ] && [ "$4" -ge 16 ] || exit 0
    geo="$1,$2 $(($3 / 2 * 2))x$(($4 / 2 * 2))"
fi

mkdir -p "$(dirname "$out")"

sink=$(pactl get-default-sink 2>/dev/null)

set -- -f "$out"
[ -n "$geo" ] && set -- "$@" -g "$geo"

case "$tool" in
*wf-recorder)
    set -- "$@" -x yuv420p
    [ -n "$sink" ] && set -- "$@" "--audio=$sink.monitor"
    ;;
*)
    [ -n "$sink" ] && set -- "$@" --audio --audio-device "$sink.monitor"
    ;;
esac

echo recording
exec "$tool" "$@"
`

    // "screen" or "area".
    property string mode: "screen"

    function start(mode) {
        if (root.busy)
            return;

        root.mode = mode;

        startDelay.restart();
    }

    function stop() {
        startDelay.stop();

        if (!recordProcess.running)
            return;

        // SIGINT lets the recorder finish the file properly.
        if (root.recording)
            recordProcess.signal(2);
        else
            recordProcess.running = false;
    }

    // Lets the panel that started this slide out of the picture.
    Timer {
        id: startDelay

        interval: 450

        onTriggered: {
            root.file = Quickshell.env("HOME") + "/Videos/recordings/recording-" + Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss") + ".mp4";

            recordProcess.command = ["sh", "-c", root.script, "record", root.mode, root.file];

            recordProcess.running = true;
        }
    }

    Process {
        id: recordProcess

        stdout: SplitParser {
            onRead: data => {
                if (data === "missing")
                    root.notify("Screen recording needs wf-recorder", "Install it, then try again.");

                if (data !== "recording")
                    return;

                root.startedAt = Date.now();
                root.elapsed = 0;
                root.recording = true;
            }
        }

        onRunningChanged: {
            if (running || !root.recording)
                return;

            root.recording = false;

            finishProcess.command = ["sh", "-c", 'if [ -s "$1" ]; then notify-send -a "Screen recorder" "Recording saved" "$1"; else notify-send -a "Screen recorder" "Recording failed" "Nothing was saved."; fi', "finish", root.file];

            finishProcess.running = true;
        }
    }

    Process {
        id: finishProcess
    }

    function notify(summary, body) {
        finishProcess.command = ["notify-send", "-a", "Screen recorder", summary, body];

        finishProcess.running = true;
    }

    Timer {
        interval: 500
        repeat: true

        running: root.recording

        onTriggered: root.elapsed = Math.floor((Date.now() - root.startedAt) / 1000)
    }
}
