// What the panel under the toolbar button does: it shows the size of the page and a list of sizes,
// and passes your choice on to "background.js", which does the resizing.

import { ALLOWED, isSame, label, loadColumns, parseSize } from "./sizes.js";
import { isLargerThanScreen, readState, resizePage } from "./resize.js";

/// How often to look at the page's size, in thousandths of a second. 500 is twice a second.
const REFRESH = 500;

/// Finds something in "popup.html" by its name.
const find = (id) => document.getElementById(id);

/// Gets a text in the language of the Mac. The texts are in the "_locales" folder.
/// "values" are filled into the gaps in the text, such as the size in "Page resized to …".
const text = (name, ...values) => browser.i18n.getMessage(name, values);

/// What the panel knows right now. Everything it shows is worked out from this.
let tab = null;
let state = null;
let isResizing = false;

/// Every button in the columns, each together with its size.
const sizeButtons = [];

/// Fills in the texts that never change.
function fillInTexts() {
    // Tells Safari and VoiceOver, which reads the screen aloud, what language this is.
    document.documentElement.lang = text("language");

    for (const element of document.querySelectorAll("[data-text]")) {
        element.textContent = text(element.dataset.text);
    }

    // The two boxes have no visible name, so VoiceOver needs one. Empty boxes show it too.
    for (const element of document.querySelectorAll("[data-label]")) {
        element.placeholder = text(element.dataset.label);
        element.ariaLabel = text(element.dataset.label);
    }
}

/// Builds the columns: up to three shapes, and the sizes the person added in the app.
function buildColumns(columns) {
    // A fourth column needs a wider panel. "popup.css" says how wide.
    document.body.classList.toggle("wide", columns.length > 3);
    find("columns").style.setProperty("--count", columns.length);

    for (const ratio of columns) {
        const column = document.createElement("section");
        const title = document.createElement("h2");
        const shape = document.createElement("span");

        // The own sizes have no shape of their own, so they get a star.
        if (ratio.isOwn) {
            shape.className = "star";
            shape.textContent = "☆";
        } else {
            shape.style.height = `${16 / ratio.shape}px`;
        }

        title.append(shape, ratio.isOwn ? text("yours") : ratio.name);
        column.append(title);

        for (const [width, height] of ratio.sizes) {
            const size = { width, height };
            const button = document.createElement("button");
            button.type = "button";
            button.textContent = label(size);
            button.addEventListener("click", () => resize(size));
            column.append(button);
            sizeButtons.push({ button, size });
        }

        find("columns").append(column);
    }
}

/// Shows what the panel knows.
function show() {
    if (!state) return;

    const canResize = !state.blocker && !isResizing;
    find("current").textContent = label(state.page);

    // The orange box appears only if there is a reason why the page can't be resized.
    find("notice").hidden = !state.blocker;
    if (state.blocker) find("notice").textContent = text(`${state.blocker}Notice`);

    let anyTooLarge = false;

    for (const { button, size } of sizeButtons) {
        const isCurrent = isSame(size, state.page);
        const isTooLarge = isLargerThanScreen(size, state, screen);
        anyTooLarge ||= isTooLarge;
        button.disabled = !canResize;
        button.classList.toggle("current", isCurrent);
        button.classList.toggle("too-large", isTooLarge);
        button.title = isTooLarge ? text("tooLargeHelp") : "";

        // Tells VoiceOver which size is the current one.
        button.ariaCurrent = isCurrent ? "true" : null;
    }

    // The bottom line would only be confusing while nothing can be clicked.
    document.querySelector("footer").hidden = Boolean(state.blocker);
    find("legend").hidden = !anyTooLarge;
    showCustomSize();
}

/// Turns the "Resize" button on only if the two boxes hold a size that can be used.
function showCustomSize() {
    const width = find("width").value;
    const height = find("height").value;
    const size = parseSize(width, height);
    const canResize = state && !state.blocker && !isResizing;
    find("resize").disabled = !canResize || !size || isSame(size, state.page);

    // Explain what is wrong, but not while a box is still empty.
    const isWrong = width !== "" && height !== "" && !size;
    if (isWrong) showStatus("allowedNumbers", `${ALLOWED.min}`, `${ALLOWED.max}`);
}

/// Shows a text in the bottom line.
function showStatus(name, ...values) {
    find("status").textContent = text(name, ...values);
}

/// Looks at the page again, so that the panel is right even if you resize the window by hand.
async function refresh() {
    try {
        // Find the tab you are looking at. The square brackets take the first one from the answer.
        [tab] = await browser.tabs.query({ active: true, currentWindow: true });
        state = await readState(browser, tab.id, tab.windowId);
        show();
    } catch (error) {
        console.error("Could not read the page:", error);
    }
}

/// Asks "background.js" to resize the page, then says how it went.
async function resize(size) {
    if (!state || state.blocker || isResizing || isSame(size, state.page)) return;

    isResizing = true;
    show();

    const request = {
        action: "resize",
        tabId: tab.id,
        windowId: tab.windowId,
        target: size,

        // Only the panel can see the display, so it has to pass these numbers on.
        screen: {
            width: screen.width,
            height: screen.height,
            availLeft: screen.availLeft,
            availTop: screen.availTop,
            availWidth: screen.availWidth,
            availHeight: screen.availHeight,
        },
    };

    let answer;
    try {
        answer = await browser.runtime.sendMessage(request);

        // Safari puts "background.js" to sleep when it has nothing to do. If it doesn't wake up in
        // time, there is no answer, and the panel does the work itself. "??=" means: only if empty.
        answer ??= await resizePage(browser, request);
    } catch (error) {
        console.error("Could not ask for a new size:", error);
    }

    isResizing = false;
    await refresh();

    if (answer?.page) {
        if (isSame(answer.page, size)) showStatus("resized", label(size));
        else showStatus("otherSize", label(size), label(answer.page));
    } else if (!answer?.blocker) {
        showStatus("failed");
    }
}

/// Remembers what is typed in a box, so that it is still there the next time the panel opens.
function rememberBox(id) {
    const box = find(id);
    box.value = localStorage.getItem(id) ?? "";
    box.addEventListener("input", () => {
        localStorage.setItem(id, box.value);
        showStatus("hint");
        showCustomSize();
    });
}

// Everything above only explains how to do things. From here on, they are really done.
fillInTexts();
buildColumns(await loadColumns(browser));
showStatus("hint");
rememberBox("width");
rememberBox("height");

// "submit" happens when you click "Resize" or press Return in one of the boxes.
find("custom").addEventListener("submit", (event) => {
    // Normally the browser would now try to load a new page. We don't want that.
    event.preventDefault();

    const size = parseSize(find("width").value, find("height").value);
    if (size) resize(size);
});

await refresh();
setInterval(() => {
    if (!isResizing) refresh();
}, REFRESH);
