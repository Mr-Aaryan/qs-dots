.pragma library

/*
 * Arithmetic for the launcher: + - * / ^, brackets, percentages, and
 * x or × for multiply. Parsed by hand rather than passed to eval, so
 * nothing typed into the search field is ever run as code.
 *
 * Returns the answer as text, or "" when the input is not a sum.
 */
function evaluate(text) {
    // "1,250" is one number, not two.
    const source = text.replace(/(\d),(?=\d{3}(?!\d))/g, "$1").replace(/[x×]/gi, "*").replace(/÷/g, "/").replace(/\s+/g, "");

    // Needs something to work out: "2024" and "-5" are not sums.
    if (!/^[\d.+\-*\/^()%]+$/.test(source) || !/[\d)%][+\-*\/^(]|\d%/.test(source))
        return "";

    let at = 0;

    // Set when the last factor was a plain percentage, as in "200 + 10%".
    let percent = false;

    function factor() {
        let value;

        percent = false;

        if (source[at] === "-" || source[at] === "+") {
            const sign = source[at++] === "-" ? -1 : 1;

            // -2^2 is -4, as on paper.
            return sign * power();
        }

        if (source[at] === "(") {
            at++;

            value = sum();

            if (source[at++] !== ")")
                throw "bracket";

            percent = false;
        } else {
            const match = /^(\d+\.?\d*|\.\d+)/.exec(source.slice(at));

            if (!match)
                throw "number";

            at += match[0].length;

            value = Number(match[0]);
        }

        while (source[at] === "%") {
            at++;

            value /= 100;

            percent = true;
        }

        return value;
    }

    function power() {
        const base = factor();

        if (source[at] !== "^")
            return base;

        at++;

        const result = Math.pow(base, power());

        percent = false;

        return result;
    }

    function product() {
        let value = power();

        while (source[at] === "*" || source[at] === "/" || source[at] === "(") {
            const operator = source[at] === "(" ? "*" : source[at++];

            const right = power();

            value = operator === "*" ? value * right : value / right;

            percent = false;
        }

        return value;
    }

    function sum() {
        let value = product();

        while (source[at] === "+" || source[at] === "-") {
            const sign = source[at++] === "-" ? -1 : 1;

            const right = product();

            // "200 + 10%" adds ten percent of the 200.
            value += sign * (percent ? value * right : right);

            percent = false;
        }

        return value;
    }

    try {
        const value = sum();

        if (at !== source.length || !isFinite(value))
            return "";

        // Hides floating point dust such as 0.30000000000000004.
        return String(Number(value.toPrecision(12)));
    } catch (error) {
        return "";
    }
}
