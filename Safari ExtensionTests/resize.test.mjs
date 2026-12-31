// Checks the Safari button without Safari: a pretend browser stands in for the real one.
// Run it with: node --test "Safari ExtensionTests/"

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

import { RATIOS, columnsFor, loadColumns, parseSize } from "../Safari Extension/Resources/sizes.js";
import {
    freeArea,
    isLargerThanScreen,
    positionFor,
    readState,
    resizePage,
} from "../Safari Extension/Resources/resize.js";

/// A display of 1512 × 982 with a menu bar on top and a Dock at the bottom.
const screen = {
    width: 1512,
    height: 982,
    availLeft: 0,
    availTop: 33,
    availWidth: 1512,
    availHeight: 879,
};

/// Opens a file from this repository and gives back its text.
const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

/// Makes a pretend Safari with one window. "options" changes how it behaves.
function pretendSafari(options = {}) {
    const { zoom = 1, state = "normal", minimumWidth = 0, blocksScripts = false } = options;

    // How long the page and the window take to follow a change, in thousandths of a second.
    const { pageDelay = 0, windowDelay = 0 } = options;
    const bars = options.bars ?? (() => 52);
    const safari = {
        window: { left: 100, top: 80, width: 1000, height: 700, state },
        updates: [],
    };

    const pageIn = (window) => ({ width: window.width, height: window.height - bars(window) });
    let shownPage = pageIn(safari.window);
    const page = () => ({ ...shownPage });

    safari.api = {
        scripting: {
            executeScript: async () => {
                if (blocksScripts) throw new Error("Not allowed on this page");
                return [{ result: page() }];
            },
        },

        tabs: { get: async () => page(), getZoom: async () => zoom },
        windows: {
            get: async () => ({ ...safari.window }),
            update: async (id, change) => {
                safari.updates.push(change);
                const changed = { ...safari.window, ...change };
                changed.width = Math.max(minimumWidth, changed.width);

                const showWindow = () => Object.assign(safari.window, changed);
                const showPage = () => (shownPage = pageIn(changed));
                if (windowDelay) setTimeout(showWindow, windowDelay);
                else showWindow();
                if (pageDelay) setTimeout(showPage, pageDelay);
                else showPage();
            },
        },
    };

    return safari;
}

/// Asks for a page size in the pretend Safari.
const resize = (safari, width, height) =>
    resizePage(safari.api, { tabId: 1, windowId: 1, target: { width, height }, screen });

test("the page gets the size, and the window is larger by the height of the bars", async () => {
    const safari = pretendSafari();
    assert.deepEqual(await resize(safari, 1280, 720), { page: { width: 1280, height: 720 } });
    assert.equal(safari.window.height, 772);
    assert.equal(safari.updates.length, 1);
});

test("a second attempt corrects bars that change with the window", async () => {
    const safari = pretendSafari({ bars: (window) => (window.width < 900 ? 90 : 52) });
    assert.deepEqual(await resize(safari, 800, 600), { page: { width: 800, height: 600 } });
    assert.equal(safari.updates.length, 2);
});

test("one try is enough when the page follows the window late", async () => {
    const safari = pretendSafari({ pageDelay: 600 });
    assert.deepEqual(await resize(safari, 1280, 720), { page: { width: 1280, height: 720 } });
    assert.equal(safari.updates.length, 1);
});

test("one try is enough when Safari starts to resize late", async () => {
    const safari = pretendSafari({ windowDelay: 600, pageDelay: 700 });
    assert.deepEqual(await resize(safari, 1280, 720), { page: { width: 1280, height: 720 } });
    assert.equal(safari.updates.length, 1);
});

test("the real size is reported if Safari doesn't go that small", async () => {
    const safari = pretendSafari({ minimumWidth: 700 });
    assert.deepEqual(await resize(safari, 640, 480), { page: { width: 700, height: 480 } });
});

test("it works on pages where Safari doesn't allow scripts", async () => {
    const safari = pretendSafari({ blocksScripts: true });
    assert.deepEqual(await resize(safari, 1024, 576), { page: { width: 1024, height: 576 } });
});

test("a zoomed page and a full-screen window are left alone", async () => {
    const zoomed = pretendSafari({ zoom: 1.5 });
    assert.deepEqual(await resize(zoomed, 1280, 720), { blocker: "zoom" });

    const fullScreen = pretendSafari({ state: "fullscreen" });
    assert.deepEqual(await resize(fullScreen, 1280, 720), { blocker: "fullscreen" });
    assert.equal(zoomed.updates.length + fullScreen.updates.length, 0);
});

test("the window moves only as far as it has to", () => {
    const corner = { left: 900, top: 500 };
    assert.deepEqual(positionFor({ width: 500, height: 300 }, corner, screen), corner);
    assert.deepEqual(positionFor({ width: 1000, height: 800 }, corner, screen), {
        left: 512,
        top: 112,
    });

    assert.deepEqual(positionFor({ width: 9000, height: 9000 }, corner, screen), {
        left: 0,
        top: 33,
    });
});

test("the menu bar is found on a second display above the first", () => {
    assert.equal(freeArea({ ...screen, availTop: -1047, availHeight: 949 }).top, 33);
});

test("Safari's bars count when checking whether a page fits", async () => {
    const state = await readState(pretendSafari().api, 1, 1);
    assert.equal(isLargerThanScreen({ width: 1280, height: 827 }, state, screen), false);
    assert.equal(isLargerThanScreen({ width: 1280, height: 828 }, state, screen), true);
});

test("typed sizes have to be whole numbers in the allowed range", () => {
    assert.deepEqual(parseSize(" 1200 ", "750"), { width: 1200, height: 750 });

    for (const wrong of ["", "49", "16385", "12.5", "1e3", "-100", "abc"]) {
        assert.equal(parseSize(wrong, "750"), null);
    }
});

test("the sizes are the same as in the app", () => {
    const swift = read("Resize Windows/Windows/Resolution.swift");

    // Only lines that hold nothing but a size. The comments mention sizes too.
    const found = [...swift.matchAll(/^ *Resolution\((\d+), (\d+)\),$/gm)];
    const inApp = found.map((match) => [Number(match[1]), Number(match[2])]);
    assert.deepEqual(RATIOS.flatMap((ratio) => ratio.sizes), inApp);
});

test("sizes turned off in the app disappear, and own sizes get a column", () => {
    const columns = columnsFor({ own: [[1000, 1000]], hidden: [[800, 600]] });
    assert.equal(columns.length, 4);
    assert.ok(!columns[0].sizes.some(([width]) => width === 800));
    assert.deepEqual(columns[3], { isOwn: true, sizes: [[1000, 1000]] });

    // Without any 4:3 sizes, that column is gone.
    const without = columnsFor({ hidden: RATIOS[0].sizes });
    assert.deepEqual(without.map((column) => column.name), ["16:9", "16:10"]);
});

test("a damaged or missing answer gives the ready-made sizes", async () => {
    const damaged = [undefined, null, {}, { own: "x", hidden: [[1], ["a", 2], null] }, { own: [[5, 5]] }];
    for (const answer of damaged) assert.deepEqual(columnsFor(answer), RATIOS);

    // Safari can refuse, or never answer at all.
    const ask = (sendNativeMessage) => loadColumns({ runtime: { sendNativeMessage } }, 20);
    assert.deepEqual(await ask(() => Promise.reject(new Error("No"))), RATIOS);
    assert.deepEqual(await ask(() => new Promise(() => {})), RATIOS);

    const good = await ask(async () => ({ own: [[1000, 1000]], hidden: [] }));
    assert.equal(good.length, 4);
});

test("every text exists in English and Romanian", () => {
    const load = (language) =>
        JSON.parse(read(`Safari Extension/Resources/_locales/${language}/messages.json`));
    const english = load("en");
    const romanian = load("ro");
    assert.deepEqual(Object.keys(romanian), Object.keys(english));

    // "$1" and "$2" are the gaps that sizes go into, so both languages need the same ones.
    const gaps = (entry) => (entry.message.match(/\$\d/g) ?? []).sort();

    for (const name of Object.keys(english)) {
        assert.ok(romanian[name].message, name);
        assert.deepEqual(gaps(romanian[name]), gaps(english[name]), name);
    }
});
