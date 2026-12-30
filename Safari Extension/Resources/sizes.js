// The sizes the Safari button offers, and small helpers for working with a size.
// The list is the same as the app's, which lives in "Resolution.swift". A test compares the two,
// so if you add a size there, add it here as well.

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
