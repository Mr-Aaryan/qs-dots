.pragma library

/*
 * Gregorian to Bikram Sambat.
 *
 * BS month lengths follow no formula; they are published year by
 * year, so they have to be listed. Up to 2083 these are the published
 * ones. 2084 to 2086 are the projections Hamro Patro shows, and should
 * be checked once each year's official calendar is out.
 *
 * Add a row to extend it. Dates outside the table give "" rather than
 * a guess.
 */
const firstYear = 2080;

const monthDays = [
    [31, 32, 31, 32, 31, 30, 30, 30, 29, 29, 30, 30], // 2080
    [31, 32, 31, 32, 31, 30, 30, 30, 29, 30, 29, 31],
    [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30],
    [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30],
    [31, 31, 32, 31, 31, 30, 30, 30, 29, 30, 30, 30], // 2084, projected
    [31, 32, 31, 32, 30, 31, 30, 30, 29, 30, 30, 30],
    [30, 32, 31, 32, 31, 30, 30, 30, 29, 30, 30, 30]
];

const monthNames = ["Baisakh", "Jestha", "Ashadh", "Shrawan", "Bhadra", "Ashwin", "Kartik", "Mangsir", "Poush", "Magh", "Falgun", "Chaitra"];

// 1 Baisakh 2080. UTC throughout, so no time zone can shift the day.
const epoch = Date.UTC(2023, 3, 14);

// `month` counts from 0, as in Date.
function format(year, month, day) {
    let days = Math.round((Date.UTC(year, month, day) - epoch) / 86400000);

    if (days < 0)
        return "";

    for (let y = 0; y < monthDays.length; y++) {
        for (let m = 0; m < 12; m++) {
            if (days < monthDays[y][m])
                return (days + 1) + " " + monthNames[m] + " " + (firstYear + y);

            days -= monthDays[y][m];
        }
    }

    return "";
}
