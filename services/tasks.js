.pragma library

/*
 * The to-do file, and dates written the way people type them.
 *
 * One task a line, readable and editable by hand:
 *
 *   - [ ] Call Ram @2026-12-30 17:00 +2026-12-29
 *   - [x] Pay bill +2026-12-29 ✓2026-12-30
 *
 * @ is when it is due, + when it was added, ✓ when it was finished.
 * All three are optional. Any other line is kept exactly as it is.
 */

const pad = value => (value < 10 ? "0" : "") + value;

const weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"];
const months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"];

const short = name => name[0].toUpperCase() + name.slice(1, 3);

// ================================================================
// DATES
//
// Days are "2026-12-30" strings throughout: they sort, compare and
// survive a round trip through the file without any time zone in play.
// ================================================================

function dayOf(date) {
    return date.getFullYear() + "-" + pad(date.getMonth() + 1) + "-" + pad(date.getDate());
}

function addDays(day, count) {
    const [y, m, d] = day.split("-").map(Number);

    return dayOf(new Date(y, m - 1, d + count));
}

function daysBetween(from, to) {
    const utc = day => {
        const [y, m, d] = day.split("-").map(Number);

        return Date.UTC(y, m - 1, d);
    };

    return Math.round((utc(to) - utc(from)) / 86400000);
}

// Milliseconds, or 0 for a task without a time.
function dueAt(task) {
    if (!task.day || !task.time)
        return 0;

    const [y, m, d] = task.day.split("-").map(Number);
    const [hours, minutes] = task.time.split(":").map(Number);

    return new Date(y, m - 1, d, hours, minutes).getTime();
}

function clock(time) {
    const [hours, minutes] = time.split(":").map(Number);

    return (hours % 12 || 12) + ":" + pad(minutes) + (hours < 12 ? " AM" : " PM");
}

// "today", "tomorrow", "yesterday", "Mon" within a week, else "Dec 3".
function dayLabel(day, today) {
    const distance = daysBetween(today, day);

    if (distance === 0)
        return "today";

    if (distance === 1)
        return "tomorrow";

    if (distance === -1)
        return "yesterday";

    const [y, m, d] = day.split("-").map(Number);

    if (Math.abs(distance) < 7)
        return short(weekdays[new Date(y, m - 1, d).getDay()]);

    return short(months[m - 1]) + " " + d;
}

// ================================================================
// FILE
// ================================================================

const taskLine = /^(\s*)[-*] \[([ xX])\] (.*?)(?: @(\d{4}-\d{2}-\d{2})(?: (\d{2}:\d{2}))?)?(?: \+(\d{4}-\d{2}-\d{2}))?(?: ✓(\d{4}-\d{2}-\d{2}))?\s*$/;

/*
 * Lines as { raw } for anything that is not a task, or { indent, done,
 * text, day, time, added, finished }.
 */
function parse(content, today) {
    const lines = content.split("\n");

    // The newline that ends the file is not a line of its own.
    if (lines[lines.length - 1] === "")
        lines.pop();

    return lines.map(raw => {
        const match = taskLine.exec(raw);

        if (!match || match[3].trim() === "")
            return {
                raw: raw
            };

        const done = match[2] !== " ";

        return {
            indent: match[1],
            done: done,
            text: match[3].trim(),
            day: match[4] ?? "",
            time: match[5] ?? "",

            // Typed in by hand, as far as anyone can tell just now.
            added: match[6] ?? today,
            finished: done ? match[7] ?? today : ""
        };
    });
}

function format(line) {
    if (line.raw !== undefined)
        return line.raw;

    let out = line.indent + "- [" + (line.done ? "x" : " ") + "] " + line.text;

    if (line.day)
        out += " @" + line.day + (line.time ? " " + line.time : "");

    if (line.added)
        out += " +" + line.added;

    if (line.done && line.finished)
        out += " ✓" + line.finished;

    return out;
}

function serialize(lines) {
    return lines.map(line => format(line) + "\n").join("");
}

// ================================================================
// TYPED DATES
//
// "call ram 5pm", "submit form tomorrow 10am", "rent on jan 5",
// "stretch in 20 min". Whatever is understood is taken out of the
// text; the panel shows how it was read before anything is saved.
// ================================================================

const monthPattern = months.map(name => name.slice(0, 3) + "(?:" + name.slice(3) + ")?").join("|").replace("may(?:)?", "may").replace("sep(?:tember)?", "sep(?:t(?:ember)?)?");

const lead = "(?:\\b(?:at|on|by)\\s+)?";

function understand(input, now) {
    const today = dayOf(now);

    let text = " " + input.trim() + " ";
    let day = "";
    let time = "";

    // Removes the first match and hands it to `use`, unless `use` turns it down.
    function take(pattern, use) {
        const match = pattern.exec(text);

        if (!match || use(match) === false)
            return false;

        text = text.slice(0, match.index) + " " + text.slice(match.index + match[0].length);

        return true;
    }

    // ---- in 20 min, in 2 hours, in 3 days --------------------------

    take(/\bin (\d{1,3}|an?) ?(m|mins?|minutes?|h|hrs?|hours?|days?|weeks?)\b/i, match => {
        const count = /^an?$/i.test(match[1]) ? 1 : Number(match[1]);
        const unit = match[2][0].toLowerCase();

        if (unit === "d" || unit === "w") {
            day = addDays(today, count * (unit === "w" ? 7 : 1));

            return;
        }

        const then = new Date(now.getTime() + count * (unit === "h" ? 3600000 : 60000));

        day = dayOf(then);
        time = pad(then.getHours()) + ":" + pad(then.getMinutes());
    });

    // ---- day -------------------------------------------------------

    let evening = false;

    if (!day) {
        take(new RegExp(lead + "\\b(today|tonight|tomorrow|tmrw?|tomm?orr?ow)\\b", "i"), match => {
            const word = match[1].toLowerCase();

            evening = word === "tonight";

            day = word === "today" || evening ? today : addDays(today, 1);
        })
        // Short names only after a word that makes them a day: "sun cream", "sat down".
        || take(new RegExp("\\b(?:(?:on|by|next|this)\\s+)?(" + weekdays.join("|") + ")\\b|\\b(?:on|by|next|this)\\s+(sun|mon|tues?|wed|thu(?:rs?)?|fri|sat)\\b", "i"), match => {
            const index = weekdays.findIndex(name => name.startsWith((match[1] ?? match[2]).toLowerCase().slice(0, 3)));

            day = addDays(today, (index - now.getDay() + 6) % 7 + 1);
        })
        || take(new RegExp(lead + "\\b(?:(" + monthPattern + ") (\\d{1,2})(?:st|nd|rd|th)?|(\\d{1,2})(?:st|nd|rd|th)? (" + monthPattern + "))\\b(?!:)", "i"), match => {
            const month = months.findIndex(name => name.startsWith((match[1] ?? match[4]).toLowerCase().slice(0, 3)));
            const date = Number(match[2] ?? match[3]);

            for (const year of [now.getFullYear(), now.getFullYear() + 1]) {
                const candidate = new Date(year, month, date);

                // Rolled over, so there is no such day: "feb 30".
                if (candidate.getMonth() !== month)
                    return false;

                day = dayOf(candidate);

                if (day >= today)
                    return;
            }
        });
    }

    // ---- time ------------------------------------------------------

    if (!time) {
        take(new RegExp(lead + "\\b(1[0-2]|0?[1-9])(?::([0-5]\\d))? ?([ap])\\.?m\\b\\.?", "i"), match => {
            const hours = Number(match[1]) % 12 + (match[3].toLowerCase() === "p" ? 12 : 0);

            time = pad(hours) + ":" + (match[2] ?? "00");
        })
        || take(new RegExp(lead + "\\b([01]?\\d|2[0-3]):([0-5]\\d)\\b", "i"), match => {
            let hours = Number(match[1]);

            /*
             * "5:30" with no am or pm: whichever comes next today, or
             * the waking one on another day. "05:30" says morning.
             */
            if (hours >= 1 && hours <= 11 && match[1].length === 1 || hours === 10 || hours === 11) {
                const passed = hours * 60 + Number(match[2]) <= now.getHours() * 60 + now.getMinutes();

                if (evening || (day === "" || day === today ? passed : hours < 7))
                    hours += 12;
            }

            time = pad(hours) + ":" + match[2];
        });

        if (time && !day) {
            const passed = time <= pad(now.getHours()) + ":" + pad(now.getMinutes());

            day = passed ? addDays(today, 1) : today;
        }

        if (evening && !time)
            time = "20:00";
    }

    text = text.replace(/\s+/g, " ").trim();

    // Nothing but a date: then it is the text.
    if (text === "")
        return {
            text: input.trim(),
            day: "",
            time: ""
        };

    return {
        text: text[0].toUpperCase() + text.slice(1),
        day: day,
        time: time
    };
}
