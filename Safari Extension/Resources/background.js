// Works in the background and waits for the small panel under the toolbar button to ask for a size.
// The panel doesn't resize the page itself, because Safari may close it while the window changes,
// and that would stop the work halfway.

import { resizePage } from "./resize.js";

// "addListener" means: whenever a message arrives, do the following.
browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
    if (message.action !== "resize") return false;

    // "then" runs once the work is finished. If something goes wrong, "catch" runs instead.
    resizePage(browser, message)
        .then(sendResponse)
        .catch((error) => {
            console.error("Could not resize the page:", error);
            sendResponse({ failed: true });
        });

    // Tells Safari to keep the line open, because the answer comes a little later.
    return true;
});
