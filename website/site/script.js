// Runs the small display on the landing page. Point at a size and an outline shows where a window
// would go. Click it, and the pretend window gets that size. It works like the preview in the app.
//
// Everything is drawn smaller by the same amount, like on a map. A place on the display is given as
// a percentage, so the drawing stays right however large it is on the page.

// The curly brackets keep the names in this file apart from those in other files.
{
    // The sizes in the app. A test compares them with "Resolution.swift", so that they stay the same.
    const sizes = {
        "4:3": [[640, 480], [800, 600], [1024, 768], [1152, 864], [1280, 960], [1400, 1050], [1600, 1200], [2048, 1536]],
        "16:9": [[960, 540], [1024, 576], [1280, 720], [1366, 768], [1600, 900], [1920, 1080], [2560, 1440], [3840, 2160]],
        "16:10": [[1024, 640], [1280, 800], [1440, 900], [1680, 1050], [1920, 1200], [2560, 1600], [2880, 1800]],
    };

    // Finds a part of the page by the name it has in "index.html".
    const find = (id) => document.getElementById(id);

    // The visitor's own display. "top" is the height of the menu bar, and "free" is the height that
    // the menu bar and the Dock leave over.
    let display = {
        width: screen.width,
        height: screen.height,
        top: screen.availTop || 0,
        free: screen.availHeight,
    };

    // On a phone that would make no sense, so show the display of a 16-inch MacBook Pro there.
    const isOwn = display.width >= 1200 && display.width > display.height;
    if (!isOwn) display = { width: 1728, height: 1117, top: 37, free: 1005 };

    // A second display can start higher or lower than the first one. Then this number says nothing
    // about the menu bar, so leave the menu bar out.
    if (display.top < 0 || display.top + display.free > display.height) {
        display.top = 0;
        display.free = Math.min(display.free, display.height);
    }

    // Where the pretend window is now.
    let current = { x: display.width * 0.06, y: display.top + display.free * 0.08, width: 1100, height: 720 };

    // Writes a size the way the app does. The special spaces keep it together on one line.
    const label = ([width, height]) => `${width}\u00a0×\u00a0${height}`;

    // Is this size larger than the free part of the display?
    const isTooBig = ([width, height]) => width > display.width || height > display.free;

    // Where the window would go with another size.
    const place = ([width, height]) => {
        const spaceX = display.width - width;
        const spaceY = display.free - height;

        // In the middle, if the box is ticked or if it doesn't fit anyway.
        if (find("center").checked || isTooBig([width, height])) {
            return { x: spaceX / 2, y: display.top + Math.max(spaceY / 2, 0), width, height };
        }

        // Otherwise as close as possible to where it was, but never partly off the display.
        const x = Math.min(current.x, spaceX);
        const y = Math.min(current.y, display.top + spaceY);
        return { x, y, width, height };
    };

    // Puts a part of the drawing in its place.
    const draw = (part, box) => {
        part.style.left = `${(box.x / display.width) * 100}%`;
        part.style.top = `${(box.y / display.height) * 100}%`;
        part.style.width = `${(box.width / display.width) * 100}%`;
        part.style.height = `${(box.height / display.height) * 100}%`;
    };

    // Shows the outline for a size, or hides it when no size is given.
    const preview = (size) => {
        const isCurrent = size && size[0] === current.width && size[1] === current.height;
        find("outline").classList.toggle("on", Boolean(size) && !isCurrent);
        if (!size) return;

        const box = place(size);

        // The part that sticks out isn't visible. Leave it out, so that the tag stays in sight.
        const left = Math.max(box.x, 0);
        const width = Math.min(box.width, display.width);
        const height = Math.min(box.height, display.height - box.y);
        draw(find("outline"), { x: left, y: box.y, width, height });
        find("tag").textContent = label(size);
    };

    // Gives the pretend window a new size.
    const resize = (size) => {
        if (isTooBig(size)) {
            preview(size);
            find("status").textContent = `${label(size)} is too large`;
            return;
        }

        current = place(size);
        draw(find("window"), current);
        find("status").textContent = label(size);
        preview();

        // Marks the button of the new size, and no other.
        for (const button of document.querySelectorAll("#sizes button")) {
            button.setAttribute("aria-pressed", button.textContent === label(size));
        }
    };

    // Makes the three columns, with one button for every size.
    for (const [ratio, list] of Object.entries(sizes)) {
        const column = document.createElement("div");
        const title = document.createElement("h3");
        title.textContent = ratio;
        column.append(title);

        for (const size of list) {
            const button = document.createElement("button");
            button.type = "button";
            button.textContent = label(size);
            button.setAttribute("aria-pressed", "false");
            if (isTooBig(size)) button.className = "big";

            // "pointer" is the mouse or a finger. "focus" is for people who use the Tab key.
            button.addEventListener("pointerenter", () => preview(size));
            button.addEventListener("pointerleave", () => preview());
            button.addEventListener("focus", () => preview(size));
            button.addEventListener("blur", () => preview());
            button.addEventListener("click", () => resize(size));
            column.append(button);
        }

        find("sizes").append(column);
    }

    // Draw everything for the first time, with one outline so that people see what it does.
    find("display").style.aspectRatio = `${display.width} / ${display.height}`;
    document.querySelector(".bar").style.height = `${(display.top / display.height) * 100}%`;
    draw(find("window"), current);
    preview([1440, 900].every((side, i) => side <= [display.width, display.free][i]) ? [1440, 900] : [1280, 720]);
    find("note").textContent =
        (isOwn ? "Drawn to scale for your display" : "Drawn to scale for a MacBook Pro display") +
        `, ${label([display.width, display.height])}. Gray sizes are larger than that.`;
}
