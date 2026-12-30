pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "tasks.js" as Format

/*
 * The to-do list, kept in ~/Notes/todo.md.
 *
 * The file is the list: it can be edited anywhere and the shell picks
 * the change up. See tasks.js for how a line looks.
 */
Item {
    id: root

    // ============================================================
    // PUBLIC API
    // ============================================================

    readonly property string dir: Quickshell.env("HOME") + "/Notes"

    // Nothing is written before the file has been read.
    property bool ready: false

    readonly property string today: Format.dayOf(DayTracker.today)

    // Moves along every few seconds, for telling what is overdue.
    property real now: Date.now()

    // Asks the notes panel to open, on "today" or "notes".
    signal openRequested(string tab)

    /*
     * Every line of the file, in order. Tasks also carry an `id`, which
     * is only good for as long as the shell runs.
     */
    property var lines: []

    readonly property var tasks: root.lines.filter(line => line.raw === undefined)

    // For today, or left over from before. Timed ones first.
    readonly property var open: root.tasks.filter(task => !task.done && task.day <= root.today).sort((a, b) => (Format.dueAt(a) || Infinity) - (Format.dueAt(b) || Infinity) || a.id - b.id)

    readonly property var later: root.tasks.filter(task => !task.done && task.day > root.today).sort((a, b) => (a.day + a.time).localeCompare(b.day + b.time) || a.id - b.id)

    readonly property var finished: root.tasks.filter(task => task.done)

    // Moved out of the list on an earlier day, from done.md.
    property var archived: []

    /*
     * Everything finished, latest first, as { text, heading } with the
     * day on the first of each day. Today's are still in the list.
     */
    readonly property var history: {
        const tasks = [...root.archived, ...root.finished].map((task, i) => ({
                    text: task.text,
                    day: task.finished,
                    order: i
                })).sort((a, b) => b.day.localeCompare(a.day) || b.order - a.order);

        return tasks.map((task, i) => ({
                    text: task.text,
                    heading: i === 0 || tasks[i - 1].day !== task.day ? root.capitalise(Format.dayLabel(task.day, root.today)) : ""
                }));
    }

    // What to do next: the nearest one with a time, else the first.
    readonly property var next: root.open.find(task => Format.dueAt(task) > root.now) ?? root.open[0] ?? null

    // "5:00 PM", "from yesterday", "Tomorrow, 10:00 AM", or "".
    function describe(task) {
        if (task.done)
            return "";

        const time = task.time ? Format.clock(task.time) : "";

        if (task.day > root.today)
            return root.capitalise(Format.dayLabel(task.day, root.today)) + (time ? ", " + time : "");

        const since = task.day || task.added;

        if (since < root.today)
            return "from " + Format.dayLabel(since, root.today);

        return time;
    }

    function isLate(task) {
        const due = Format.dueAt(task);

        return !task.done && due > 0 && due < root.now;
    }

    // How a typed line would be saved, as "Tomorrow, 10:00 AM", or "".
    function preview(text) {
        const task = Format.understand(text, new Date());

        if (!task.day)
            return "";

        return root.capitalise(Format.dayLabel(task.day, root.today)) + (task.time ? ", " + Format.clock(task.time) : "");
    }

    function capitalise(text) {
        return text.charAt(0).toUpperCase() + text.slice(1);
    }

    // ============================================================
    // CHANGES
    // ============================================================

    property int lastId: 0

    function add(text) {
        if (!root.ready || text.trim() === "")
            return;

        const task = Object.assign({
            id: ++root.lastId,
            indent: "",
            done: false,
            added: root.today,
            finished: ""
        }, Format.understand(text, new Date()));

        root.skipIfPassed(task);

        root.commit([...root.lines, task]);
    }

    function update(id, changes) {
        root.commit(root.lines.map(line => line.id === id ? Object.assign({}, line, changes) : line));
    }

    function toggle(id) {
        const task = root.tasks.find(task => task.id === id);

        if (task)
            root.update(id, {
                done: !task.done,
                finished: task.done ? "" : root.today
            });
    }

    /*
     * Dates typed into an edited text replace the old ones. Without
     * any, the task keeps what it had.
     */
    function edit(id, text) {
        if (text.trim() === "")
            return;

        const changes = Format.understand(text, new Date());

        if (!changes.day) {
            delete changes.day;
            delete changes.time;
        }

        root.skipIfPassed(changes);

        root.update(id, changes);
    }

    // The last task removed, for undo().
    property var removed: null

    function remove(id) {
        const index = root.lines.findIndex(line => line.id === id);

        if (index === -1)
            return;

        root.removed = {
            index: index,
            line: root.lines[index]
        };

        root.commit(root.lines.filter(line => line.id !== id));
    }

    function undo() {
        if (!root.removed)
            return;

        const lines = [...root.lines];

        lines.splice(root.removed.index, 0, root.removed.line);

        root.removed = null;

        root.commit(lines);
    }

    // ============================================================
    // FILE
    // ============================================================

    /*
     * What was written in the last moments. A read that is still under
     * way when the next change is made comes back with one of these,
     * and must not undo that change.
     */
    property var recentWrites: []

    Timer {
        id: forgetWrites

        interval: 2000

        onTriggered: root.recentWrites = []
    }

    function commit(lines) {
        if (!root.ready)
            return;

        root.lines = lines;

        const content = Format.serialize(lines);

        root.recentWrites = [...root.recentWrites, content];

        forgetWrites.restart();

        todoFile.setText(content);
    }

    function read(content) {
        if (root.ready && (content === Format.serialize(root.lines) || root.recentWrites.includes(content)))
            return;

        root.lines = Format.parse(content, root.today).map(line => {
            if (line.raw === undefined)
                line.id = ++root.lastId;

            return line;
        });

        root.ready = true;

        root.archive();
    }

    // So that everything below can count on the files being there.
    Process {
        running: true

        command: ["sh", "-c", 'mkdir -p "$1" "$2" && touch "$1/todo.md" "$1/done.md" "$2/tasks.json"', "prepare", root.dir, Storage.dir]

        onExited: {
            todoFile.path = root.dir + "/todo.md";
            doneFile.path = root.dir + "/done.md";
            stateFile.path = Storage.dir + "/tasks.json";

            todoFile.reload();
            doneFile.reload();
            stateFile.reload();
        }
    }

    FileView {
        id: todoFile

        watchChanges: true

        onFileChanged: todoFile.reload()

        onLoaded: root.read(todoFile.text())
    }

    // ============================================================
    // NEW DAY
    //
    // Unfinished tasks need nothing: they are simply still there.
    // Finished ones move to done.md, and leave the list only once they
    // are safely in it.
    // ============================================================

    onTodayChanged: root.archive()

    // Only ever read here; archive() adds to the end of it.
    FileView {
        id: doneFile

        watchChanges: true

        onFileChanged: doneFile.reload()

        onLoaded: root.archived = Format.parse(doneFile.text(), root.today).filter(line => line.done)
    }

    property var archiving: []

    Process {
        id: archiveProcess

        onExited: function (exitCode) {
            const moved = root.archiving;

            root.archiving = [];

            if (exitCode === 0)
                root.commit(root.lines.filter(line => !moved.includes(Format.format(line))));
        }
    }

    function archive() {
        if (!root.ready || archiveProcess.running)
            return;

        const old = root.finished.filter(task => task.finished < root.today).map(Format.format);

        if (old.length === 0)
            return;

        root.archiving = old;

        archiveProcess.command = ["sh", "-c", 'printf "%s\\n" "$2" >> "$1"', "archive", root.dir + "/done.md", old.join("\n")];

        archiveProcess.running = true;
    }

    // ============================================================
    // REMINDERS
    // ============================================================

    /*
     * `reminded` holds what has gone off already, so a restart does not
     * repeat it, and `greeted` the last day the summary was shown.
     */
    property var memory: null

    FileView {
        id: stateFile

        onLoaded: {
            let saved = {};

            try {
                saved = JSON.parse(stateFile.text());
            } catch (error) {}

            // Only the first read counts; the shell is all that writes it.
            if (root.memory === null)
                root.memory = Object.assign({
                    greeted: "",
                    reminded: {},
                    sticky: null
                }, saved);
        }
    }

    function saveState(changes) {
        if (root.memory === null)
            return;

        root.memory = Object.assign({}, root.memory, changes);

        stateFile.setText(JSON.stringify(root.memory));
    }

    function reminderKey(task) {
        return task.day + " " + task.time + " " + task.text;
    }

    function markReminded(tasks) {
        const reminded = {};

        // Drops the ones from over a week ago.
        for (const key in root.memory.reminded) {
            if (Date.now() - root.memory.reminded[key] < 7 * 86400000)
                reminded[key] = root.memory.reminded[key];
        }

        for (const task of tasks)
            reminded[root.reminderKey(task)] = Date.now();

        root.saveState({
            reminded: reminded
        });
    }

    // "today 2pm" typed at three is a note of when, not a reminder.
    function skipIfPassed(task) {
        const due = Format.dueAt(task);

        if (root.memory !== null && due > 0 && due <= Date.now())
            root.markReminded([task]);
    }

    Timer {
        interval: 5000
        repeat: true

        running: root.ready && root.memory !== null

        onTriggered: {
            root.now = Date.now();

            root.greet();
            root.remind();
        }
    }

    // Once a day, when the computer is first used.
    function greet() {
        // Not at midnight, to someone still up from the day before.
        if (root.memory.greeted === root.today || new Date().getHours() < 5)
            return;

        root.saveState({
            greeted: root.today
        });

        const count = root.open.length;

        if (count === 0)
            return;

        Alert.show(count === 1 ? "1 thing to do today" : count + " things to do today", root.open.map(task => task.text).join(" • "), {
            open: "Open list"
        }, () => root.openRequested("today"));
    }

    function remind() {
        const due = root.open.filter(task => {
            const at = Format.dueAt(task);

            return at > 0 && at <= root.now && root.memory.reminded[root.reminderKey(task)] === undefined;
        });

        if (due.length === 0)
            return;

        root.markReminded(due);

        // Several at once means the computer was off for them.
        if (due.length > 1) {
            Alert.show(due.length + " reminders", due.map(task => task.text).join(" • "), {
                open: "Open list"
            }, () => root.openRequested("today"));

            return;
        }

        const key = root.reminderKey(due[0]);

        Alert.show("Reminder", due[0].text, {
            done: "Done",
            snooze: "In 10 min"
        }, answer => {
            // Looked up again: the file may have been read anew since.
            const task = root.open.find(task => root.reminderKey(task) === key);

            if (!task)
                return;

            if (answer === "done") {
                root.toggle(task.id);

                return;
            }

            const then = new Date(Date.now() + 10 * 60000);

            root.update(task.id, {
                day: Format.dayOf(then),
                time: Qt.formatTime(then, "HH:mm")
            });
        });
    }
}
