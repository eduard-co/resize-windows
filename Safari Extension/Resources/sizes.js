// The sizes the Safari button offers, and small helpers for working with a size.
//
// The ready-made list is the same as the app's, which lives in "Resolution.swift". A test compares
// the two, so if you add a size there, add it here as well. In the app's settings, people can turn
// off some of these and add their own. At the end of this file we ask the app about that.

// "export" lets the other files use what follows it.

/// The three columns. Each size is a pair: first the width, then the height.
export const RATIOS = [
    {
        name: "4:3",
        shape: 4 / 3,
        sizes: [
            [640, 480],
            [800, 600],
            [1024, 768],
            [1152, 864],
            [1280, 960],
            [1400, 1050],
            [1600, 1200],
            [2048, 1536],
        ],
    },

    {
        name: "16:9",
        shape: 16 / 9,
        sizes: [
            [960, 540],
            [1024, 576],
            [1280, 720],
            [1366, 768],
            [1600, 900],
            [1920, 1080],
            [2560, 1440],
            [3840, 2160],
        ],
    },

    {
        name: "16:10",
        shape: 16 / 10,
        sizes: [
            [1024, 640],
            [1280, 800],
            [1440, 900],
            [1680, 1050],
            [1920, 1200],
            [2560, 1600],
            [2880, 1800],
        ],
    },
];

/// The smallest and largest number you can type for a custom size.
export const ALLOWED = { min: 50, max: 16384 };

/// Writes a size the way people read it, such as "1280 × 720".
export function label(size) {
    return `${size.width} × ${size.height}`;
}

/// Says whether two sizes are the same. The answer is yes (true) or no (false).
export function isSame(a, b) {
    return a.width === b.width && a.height === b.height;
}

/// Turns the text typed into the two boxes into a size.
/// Gives back "null", which means nothing, if the text isn't two whole numbers in the allowed
/// range.
export function parseSize(widthText, heightText) {
    const numbers = [widthText, heightText].map((text) => {
        const trimmed = text.trim();

        // This pattern means: only the digits 0 to 9, and at least one of them.
        return /^[0-9]+$/.test(trimmed) ? Number(trimmed) : NaN;
    });

    const areAllowed = numbers.every((n) => n >= ALLOWED.min && n <= ALLOWED.max);
    return areAllowed ? { width: numbers[0], height: numbers[1] } : null;
}

/// How long to wait for the app's answer, in thousandths of a second. It normally takes much less.
const LONGEST_WAIT = 1000;

/// Checks a list of sizes that came from outside this file, and keeps only the pairs that make sense.
function readPairs(list) {
    if (!Array.isArray(list)) return [];

    return list.filter(
        (pair) =>
            Array.isArray(pair) &&
            pair.length === 2 &&
            pair.every((n) => Number.isInteger(n) && n >= ALLOWED.min && n <= ALLOWED.max),
    );
}

/// Makes the columns to show, from the sizes the person added ("own") and turned off ("hidden").
/// A column without any sizes left is skipped. The last column holds the own sizes, and it has no
/// "shape", because they can have any.
export function columnsFor(saved) {
    const own = readPairs(saved?.own);

    // Two lists are never "the same" for a computer, even if they hold the same numbers. Texts are,
    // so we turn each pair into a text such as "800,600" before comparing.
    const hidden = new Set(readPairs(saved?.hidden).map(String));

    const columns = RATIOS.map((ratio) => ({
        ...ratio,
        sizes: ratio.sizes.filter((size) => !hidden.has(String(size))),
    })).filter((ratio) => ratio.sizes.length > 0);

    if (own.length > 0) columns.push({ isOwn: true, sizes: own });

    // If something went wrong and nothing is left, show everything.
    return columns.length > 0 ? columns : RATIOS;
}

/// Asks the app which columns to show. "api" is the set of tools Safari gives to extensions. If no
/// answer comes, we use the ready-made sizes.
export async function loadColumns(api, wait = LONGEST_WAIT) {
    // "race" takes whichever comes first: the answer, or the end of the waiting time.
    const timeout = new Promise((done) => setTimeout(done, wait));

    try {
        // Safari sends this to "SafariWebExtensionHandler.swift". It ignores the first part, but
        // wants something there.
        const answer = api.runtime.sendNativeMessage("application.id", { action: "sizes" });
        return columnsFor(await Promise.race([answer, timeout]));
    } catch (error) {
        console.error("Could not ask the app for its sizes:", error);
        return RATIOS;
    }
}
