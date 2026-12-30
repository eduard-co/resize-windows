// The part that does the work: it measures the web page and gives it the size you picked.
//
// Safari can only resize its whole window, not the page inside it. The window is larger than the
// page, because it also holds the toolbar, the tabs and maybe a sidebar. So we measure how much
// space those take, and make the window that much larger than the size you picked.
//
// In this file, "api" is the set of tools Safari gives to extensions. It is handed in from outside,
// so that the tests can use a pretend Safari instead of a real one.
//
// Many of these tools need a moment to answer. "await" means: wait here for the answer. A function
// that waits has to be marked "async".

import { isSame } from "./sizes.js";

/// How often to look at the page while its window is changing, in thousandths of a second.
const PAUSE = 50;

/// How many times to look before giving up on a change. With the pause, this is about 2 seconds.
const MOST_LOOKS = 40;

/// Once the page has kept the same size for this many looks, it has stopped changing.
const LOOKS_WITHOUT_CHANGE = 6;

/// How many times to correct the window if the page didn't get the right size.
const MOST_ATTEMPTS = 3;

/// Measures the page in a tab.
export async function measurePage(api, tabId) {
    try {
        // This runs one small function inside the page. It reads the two numbers that the website
        // itself would see. Clicking the toolbar button is what allows us to do this.
        const [answer] = await api.scripting.executeScript({
            target: { tabId },
            func: () => ({ width: window.innerWidth, height: window.innerHeight }),
        });

        if (answer?.result?.width > 0) return answer.result;
    } catch {
        // Safari doesn't allow this on some pages, such as its own start page. That is fine: the
        // lines below use another way.
    }

    // The other way: ask Safari how large the tab is.
    const tab = await api.tabs.get(tabId);
    return { width: Math.round(tab.width), height: Math.round(tab.height) };
}

/// Finds out everything the button needs to know about the page and its window.
export async function readState(api, tabId, windowId) {
    // "Promise.all" asks all three questions at once and waits until every answer is in.
    const [page, zoom, browserWindow] = await Promise.all([
        measurePage(api, tabId),
        api.tabs.getZoom(tabId),
        api.windows.get(windowId),
    ]);

    return { page, blocker: findBlocker(zoom, browserWindow), window: browserWindow };
}

/// The reason why the page can't be resized right now, or "null" (nothing) if it can.
function findBlocker(zoom, browserWindow) {
    if (browserWindow.state === "fullscreen") return "fullscreen";

    // A zoom of 1 means 100%. Computers store some numbers with a tiny error, so anything very
    // close to 1 counts too.
    if (Math.abs(zoom - 1) > 0.001) return "zoom";

    return null;
}

/// How large the window has to be for the page to get the size "target".
export function windowSizeFor(target, state) {
    return {
        width: target.width + state.window.width - state.page.width,
        height: target.height + state.window.height - state.page.height,
    };
}

/// The free part of the display: everything except the menu bar and the Dock.
/// Positions are counted from the top left corner of the display.
export function freeArea(screen) {
    // On a second display, the numbers can be counted from another display's corner. In that case
    // they are too large to be the space beside the Dock or the menu bar.
    const besides = screen.width - screen.availWidth;
    const above = screen.height - screen.availHeight;
    const left = screen.availLeft >= 0 && screen.availLeft <= besides ? screen.availLeft : 0;
    const top = screen.availTop >= 0 && screen.availTop <= above ? screen.availTop : above;

    return { left, top, width: screen.availWidth, height: screen.availHeight };
}

/// Says whether the page would be too large for the display.
export function isLargerThanScreen(target, state, screen) {
    const needed = windowSizeFor(target, state);
    return needed.width > screen.availWidth || needed.height > screen.availHeight;
}

/// Where to put the window so that all of it stays visible. It moves only as far as it has to.
/// If the window is too large for the display, its top left corner stays visible.
export function positionFor(size, browserWindow, screen) {
    const free = freeArea(screen);
    const furthestLeft = free.left + free.width - size.width;
    const furthestTop = free.top + free.height - size.height;

    return {
        left: Math.max(free.left, Math.min(browserWindow.left, furthestLeft)),
        top: Math.max(free.top, Math.min(browserWindow.top, furthestTop)),
    };
}

/// Says whether the page has followed its window. If the window became wider, the page should have
/// become wider too, and the same goes for the height.
function hasFollowed(before, now) {
    // "every" checks both words in the list, and says yes only if both are fine.
    const isInStep = ["width", "height"].every((side) => {
        const windowChanged = now.window[side] !== before.window[side];
        const pageChanged = now.page[side] !== before.page[side];
        return windowChanged === pageChanged;
    });

    return isInStep && !isSame(now.page, before.page);
}

/// Waits until the page has the size "target", or until nothing changes anymore. Gives back what
/// it found last.
///
/// Safari doesn't always resize at once, and the page can lag behind its window. If we measured too
/// early, it would look as if Safari had refused. So we stop early only once the page has followed
/// the window.
async function waitForPage(api, { tabId, windowId, target }, before) {
    let last = await readState(api, tabId, windowId);
    let unchanged = 0;

    for (let look = 0; look < MOST_LOOKS; look += 1) {
        if (isSame(last.page, target)) break;
        if (unchanged >= LOOKS_WITHOUT_CHANGE && hasFollowed(before, last)) break;

        // This is how you say "do nothing for a moment".
        await new Promise((done) => setTimeout(done, PAUSE));

        const now = await readState(api, tabId, windowId);
        const isUnchanged = isSame(now.page, last.page) && isSame(now.window, last.window);
        unchanged = isUnchanged ? unchanged + 1 : 0;
        last = now;
    }

    return last;
}

/// Gives the page the size "target". The answer holds either a "blocker", which is the reason why
/// nothing happened, or the size the page really got.
export async function resizePage(api, request) {
    // This takes the four things we need out of the request and gives each its own name.
    const { tabId, windowId, target, screen } = request;
    let state = await readState(api, tabId, windowId);

    // The first attempt is nearly always right. The others are for when Safari's bars change their
    // size along with the window.
    for (let attempt = 0; attempt < MOST_ATTEMPTS; attempt += 1) {
        if (state.blocker) return { blocker: state.blocker };
        if (isSame(state.page, target)) break;

        const size = windowSizeFor(target, state);
        const position = positionFor(size, state.window, screen);

        // Mention the position only if the window has to move.
        const change = { ...size };
        if (position.left !== state.window.left) change.left = position.left;
        if (position.top !== state.window.top) change.top = position.top;

        const before = state;
        await api.windows.update(windowId, change);
        state = await waitForPage(api, request, before);

        // Nothing changed, so Safari doesn't allow this size. Asking again wouldn't help.
        if (isSame(state.page, before.page)) break;
    }

    return { page: state.page };
}
