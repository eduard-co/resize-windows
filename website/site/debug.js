// The secret side of the landing page. A click on the small π in the corner turns the page over, and
// on the back is a computer from 1995. Its windows really work: you can drag and resize them.
//
// The file has four parts:
//   1. The logs. One writes down what happens on this page, and never leaves the browser. The other is
//      a copy of the app's own.
//   2. The desktop: windows, menus, messages and the pretend displays.
//   3. The noise of a modem, the box that connected computers over the telephone back then.
//   4. Turning the page over, and starting the old computer.

// The curly brackets keep the names in this file apart from those in "script.js".
{
    // Finds one part of the page, or all parts that match. "#" is a name and "." is a kind.
    const one = (what, inside = document) => inside.querySelector(what);
    const all = (what, inside = document) => [...inside.querySelectorAll(what)];

    // Waits for a number of milliseconds. A thousand of them make one second.
    const wait = (time) => new Promise((done) => setTimeout(done, time));

    // Writes a size the way the app does.
    const label = (width, height) => `${Math.round(width)} × ${Math.round(height)}`;

    // Some people asked their device to avoid moving things around. Then nothing here moves by itself.
    const isCalm = () => matchMedia("(prefers-reduced-motion: reduce)").matches;


    // PART 1: THE LOGS

    // Adds a line, with the time in front of it, and scrolls to it. "textContent" shows the text
    // exactly as it is.
    const addLine = (log, text) => {
        const line = document.createElement("li");
        const time = document.createElement("time");
        time.textContent = new Date().toLocaleTimeString("en-GB");
        line.append(time, text);
        log.append(line);

        // Forget the oldest lines, so that the list doesn't grow forever.
        while (log.children.length > 200) log.firstChild.remove();
        log.scrollTop = log.scrollHeight;
    };

    // Writes in the log of this page.
    const write = (text) => addLine(one("#log"), text);


    // The copy of the app's own log. It has made-up windows, so its scans are made up as well: how long
    // each one took, in thousandths of a second. The real app looks at all windows once per second.
    const appLines = one(".mac ol");
    let scans = [28, 22, 17, 20, 45, 23, 20];
    const showNewest = () => { appLines.scrollTop = appLines.scrollHeight; };

    // Does one pretend scan. Like the real one, it only writes a line if "Every scan" is on.
    const scan = () => {
        // Nobody can see it on the front of the page, or when another tab is open.
        if (one("#debug").hidden || document.hidden) return;

        // Keep the last thousand, so that the list doesn't grow forever.
        const time = Math.round(16 + Math.random() * 22);
        scans = [...scans, time].slice(-1000);
        const average = Math.round(scans.reduce((sum, next) => sum + next) / scans.length);
        one("#scans").textContent = `Scan: ${time} ms, average ${average} ms, slowest ${Math.max(...scans)} ms`;
        if (one("#every-scan").checked) addLine(appLines, `Scan: 7 windows in ${time} ms`);
    };
    setInterval(scan, 1000);

    // Copies all lines, ready to paste. The browser may refuse that.
    const copyLog = async () => {
        const lines = all("li", appLines).map((line) => `${one("time", line).textContent}  ${line.lastChild.textContent}`);
        try {
            await navigator.clipboard.writeText(lines.join("\n"));
            write(`Copied ${lines.length} lines of the app’s log`);
        } catch {
            write("The browser didn’t allow copying");
        }
    };

    // Empties the log, and starts counting again.
    const clearLog = () => {
        appLines.replaceChildren();
        scans = [];
        one("#scans").textContent = "No scans yet";
    };


    // PART 2: THE DESKTOP

    const monitor = one("#crt");
    const desktop = one("#desktop");
    const windows = all(".win");
    const nameOf = (win) => one("h2", win).textContent;

    // On a phone the windows stand below each other and stay where they are.
    const isPhone = () => matchMedia("(max-width: 760px)").matches;

    // Puts one window on top of the others.
    let highest = 1;
    const bringToFront = (win) => {
        for (const other of windows) other.classList.toggle("front", other === win);
        win.style.zIndex = ++highest;
    };

    // Moves a window, but never so far that its title can't be reached any more.
    const move = (win, x, y) => {
        const right = desktop.clientWidth - win.offsetWidth;
        const bottom = desktop.clientHeight - 34;
        win.style.left = `${Math.max(Math.min(x, right), 0)}px`;
        win.style.top = `${Math.max(Math.min(y, bottom), 0)}px`;
    };

    // Resizes a window. It can't get too small or stick out, so it may get another size than the one
    // that was asked for. That is exactly what the real app has to deal with too.
    // The strip at the bottom is for the π, which would otherwise lie on the window's corner.
    const resize = (win, width, height) => {
        width = Math.max(Math.min(width, desktop.clientWidth - win.offsetLeft), 240);
        height = Math.max(Math.min(height, desktop.clientHeight - win.offsetTop - 46), 140);
        win.style.width = `${width}px`;
        win.style.height = `${height}px`;

        // The log of this page keeps its newest line in sight.
        for (const lines of all("#log", win)) lines.scrollTop = lines.scrollHeight;
    };

    // Resizes a window with a modern Mac window in it, its "scene". The scene keeps its shape, and
    // "debug.css" makes its height follow, so only the width has to be worked out.
    const resizeInShape = (win, width, height) => {
        const scene = one(".scene", win);
        const shape = Number(scene.style.getPropertyValue("--shape"));

        // What the window has around the scene: borders at the sides, the title and the line below it.
        const sides = win.offsetWidth - scene.offsetWidth;
        const rest = win.offsetHeight - scene.offsetHeight;
        const widthFor = (someHeight) => (someHeight - rest) * shape + sides;

        // The pointer asks for a width and a height that rarely fit together, so take the middle.
        const wanted = (width + widthFor(height)) / 2;
        const room = desktop.clientHeight - 46;
        const largest = Math.min(desktop.clientWidth, widthFor(room));
        win.style.width = `${Math.max(Math.min(wanted, largest), 240)}px`;

        // At the edge of the screen it moves up or left to make room, so it can fill the whole screen.
        const left = Math.min(win.offsetLeft, desktop.clientWidth - win.offsetWidth);
        const top = Math.min(win.offsetTop, room - win.offsetHeight);
        move(win, left, top);
        showNewest();
    };

    // Writes down how a resize went, in the same words as the app's own log. Nothing is smaller than 0,
    // even if someone drags the corner far past the other side.
    const report = (win, width, height) => {
        const asked = label(Math.max(width, 0), Math.max(height, 0));
        const got = label(win.offsetWidth, win.offsetHeight);
        write(`${nameOf(win)}: asked for ${asked}, got ${got}`);
    };

    // Follows the mouse or a finger from the moment it presses "handle" until it lets go. "during"
    // hears how far it has moved, and "after" hears it once at the end.
    const follow = (handle, start, during, after) => {
        handle.addEventListener("pointerdown", (press) => {
            if (isPhone() || press.button !== 0) return;
            const from = start();
            let distance;

            // Keeps following, also when the pointer is quicker than the window.
            handle.setPointerCapture(press.pointerId);
            handle.onpointermove = (event) => {
                distance = [event.clientX - press.clientX, event.clientY - press.clientY];
                during(from, ...distance);
            };
            handle.onlostpointercapture = () => {
                handle.onpointermove = null;
                if (distance) after(from, ...distance);
            };
        });
    };

    for (const win of windows) {
        const title = one("h2", win);
        const change = one(".scene", win) ? resizeInShape : resize;

        // The title gets a piece of plain background, so that the stripes stop beside the words.
        const words = document.createElement("span");
        words.textContent = title.textContent;
        title.replaceChildren(words);

        // The corner that resizes the window.
        const corner = document.createElement("button");
        corner.type = "button";
        corner.className = "grow";
        corner.setAttribute("aria-label", `Resize ${words.textContent} with the arrow keys`);
        win.append(corner);

        win.addEventListener("pointerdown", () => bringToFront(win));
        win.addEventListener("focusin", () => bringToFront(win));

        follow(
            title,
            () => [win.offsetLeft, win.offsetTop],
            ([x, y], right, down) => move(win, x + right, y + down),
            () => write(`${nameOf(win)}: moved to ${win.offsetLeft}, ${win.offsetTop}`));

        follow(
            corner,
            () => [win.offsetWidth, win.offsetHeight],
            ([width, height], right, down) => change(win, width + right, height + down),
            ([width, height], right, down) => report(win, width + right, height + down));

        // The same with the arrow keys, 20 steps at a time.
        corner.addEventListener("keydown", (event) => {
            const steps = { ArrowLeft: [-20, 0], ArrowRight: [20, 0], ArrowUp: [0, -20], ArrowDown: [0, 20] };
            const step = steps[event.key];
            if (!step) return;
            event.preventDefault();

            const wanted = [win.offsetWidth + step[0], win.offsetHeight + step[1]];
            change(win, ...wanted);
            report(win, ...wanted);
        });
    }

    // Puts all windows back where "index.html" wants them. On a low screen they move up, so that the
    // corner that resizes them can be reached.
    const tidyUp = () => {
        for (const win of windows) {
            for (const name of ["left", "top", "width", "height"]) win.style[name] = "";
            if (!isPhone()) move(win, win.offsetLeft, Math.min(win.offsetTop, desktop.clientHeight - 46 - win.offsetHeight));
            bringToFront(win);
        }
    };

    // Shows a message in the middle of the screen.
    const say = (text) => {
        one("#message").textContent = text;
        one("#alert").showModal();
    };

    // Pretends that the display has another size. Without a size, it is the real one again.
    const pretend = (button) => {
        const [width, height] = button.dataset.display.split(" ").map(Number);
        monitor.classList.toggle("pretend", Boolean(height));
        monitor.style.width = height ? `${width}px` : "";
        monitor.style.height = height ? `${height}px` : "";

        // If the browser window is smaller than that, make the whole display smaller to fit.
        const fit = height ? Math.min(innerWidth / (width + 60), innerHeight / (height + 60), 1) : 1;
        monitor.style.zoom = fit;

        for (const other of all("[data-display]")) other.setAttribute("aria-pressed", other === button);
        write(height
            ? `Displays: pretending that this one is ${label(width, height)}`
            : "Displays: back to the real one");
        tidyUp();
    };

    // Shows the picture of the main window in another language, such as "ro".
    const speak = (button) => {
        const code = button.dataset.language;
        const name = code === "en" ? "images/main" : `images/debug-main-${code}`;
        one("#win-main source").srcset = `${name}-dark.png`;
        one("#win-main img").src = `${name}-light.png`;
        for (const other of all("[data-language]")) other.setAttribute("aria-pressed", other === button);
        write(`Language: ${code}. The real app has to start again for this`);
    };
    for (const button of all("[data-language]")) button.addEventListener("click", () => speak(button));

    // What the menu items, icons and buttons do. The words are the ones after "data-do".
    const actions = {
        about: () => say("Resize Windows, the debug side. Best viewed in any browser, at any size. That’s the whole point."),
        trash: () => say("The Trash can’t be emptied, because a bug in it is still in use."),
        tidy: () => { tidyUp(); write("Tidied up"); },
        dial: () => dial(),
        restart: () => start(),
        copyLog,
        clearLog,
        leave: () => { location.hash = "top"; },
    };
    for (const button of all("[data-do]")) button.addEventListener("click", () => actions[button.dataset.do]());
    for (const button of all("[data-display]")) button.addEventListener("click", () => pretend(button));

    // Opens the menu that was clicked and closes the others. A click anywhere else, or the Escape key,
    // closes them all.
    const menus = all(".menu > button");
    const openMenu = (menu) => {
        for (const other of menus) other.setAttribute("aria-expanded", other === menu);
    };
    addEventListener("click", (event) => {
        const menu = menus.find((button) => button.contains(event.target));
        openMenu(menu?.getAttribute("aria-expanded") === "false" ? menu : null);
    });
    addEventListener("keydown", (event) => {
        if (event.key === "Escape") openMenu(null);
    });

    // The clock. It is right, as far as the visitor's own clock is.
    const tick = () => {
        one("#clock").textContent = new Date().toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
    };
    tick();
    setInterval(tick, 5000);


    // PART 3: THE MODEM

    // Plays the sound of a modem that calls another one: a telephone number, two long tones, and then
    // noise. Nothing is downloaded, the browser makes every sound itself.
    let isDialing = false;
    const dial = async () => {
        if (isDialing) return;
        isDialing = true;

        const audio = new AudioContext();
        const volume = audio.createGain();
        volume.gain.value = 0.05;
        volume.connect(audio.destination);

        // Plays one tone. "at" is when it starts and "length" how long it lasts, in seconds.
        const tone = (pitch, at, length) => {
            const sound = audio.createOscillator();
            sound.frequency.value = pitch;
            sound.connect(volume);
            sound.start(audio.currentTime + at);
            sound.stop(audio.currentTime + at + length);
        };

        // Every key of a telephone plays two tones at once: one for its row, one for its column.
        write("Modem: dialing 555 0195");
        [..."5550195"].forEach((key, place) => {
            const number = key === "0" ? 10 : Number(key) - 1;
            tone([697, 770, 852, 941][Math.floor(number / 3)], place * 0.13, 0.08);
            tone([1209, 1336, 1477][number % 3], place * 0.13, 0.08);
        });

        // The two modems say hello.
        tone(2100, 1.5, 0.9);
        tone(1300, 2.5, 0.4);
        tone(2250, 2.9, 0.5);
        tone(1200, 3.3, 0.3);

        // Noise is nothing more than a long list of random numbers.
        const noise = audio.createBuffer(1, audio.sampleRate * 1.6, audio.sampleRate);
        const values = noise.getChannelData(0);
        for (let place = 0; place < values.length; place += 1) values[place] = Math.random() * 2 - 1;

        // Let only the middle tones through, like a telephone does.
        const telephone = audio.createBiquadFilter();
        telephone.type = "bandpass";
        telephone.frequency.value = 1700;
        telephone.connect(volume);

        const hiss = audio.createBufferSource();
        hiss.buffer = noise;
        hiss.connect(telephone);
        hiss.start(audio.currentTime + 3.6);

        await wait(5300);
        audio.close();
        write("Modem: connected at 28800, or so it says");
        isDialing = false;
        receiveLog();
    };

    // Lets the lines of the app's log come in slowly, from top to bottom. Taking the word "slow" away
    // and putting it back starts the animation in "debug.css" again. Reading a size in between makes
    // the browser notice.
    const receiveLog = () => {
        const lines = one(".mac");
        lines.classList.remove("slow");
        lines.offsetWidth;
        lines.classList.add("slow");
        showNewest();
    };


    // PART 4: TURNING THE PAGE OVER

    const sides = { front: one("#front"), debug: one("#debug") };
    const titles = { front: document.title, debug: "π" };
    const boot = one("#boot");
    let shown = "front";

    // Starts the old computer: a few lines on a black screen, and then the desktop. A click or a key
    // skips the lines.
    let startNumber = 0;
    const start = async () => {
        const number = ++startNumber;
        tidyUp();

        const finish = () => {
            // Someone may have skipped it already, or started it again. Then this one is too late.
            if (number !== startNumber || boot.hidden) return;
            boot.hidden = true;
            removeEventListener("keydown", finish);
            write("Started. Hello!");
            receiveLog();
            one("#found").focus({ preventScroll: true });
        };

        boot.hidden = false;
        boot.textContent = "";
        if (isCalm()) return finish();

        boot.onclick = finish;
        addEventListener("keydown", finish);

        const lines = [
            ["π\n\n", 500],
            ["RESIZE WINDOWS DEV\n", 200],
            ["Today is not really 1995\n\n", 300],
            ["Memory ......... enough\n", 180],
            ["Pointer ........ found, it just clicked something\n", 260],
            [`Display ........ ${label(screen.width, screen.height)}, wow\n`, 320],
            ["Modem .......... CONNECT 28800\n\n", 480],
            ["Turning the page over", 200],
            [".", 200],
            [".", 200],
            [".", 350],
        ];
        for (const [text, time] of lines) {
            if (number !== startNumber || boot.hidden) return;
            boot.append(text);
            await wait(time);
        }
        finish();
    };

    // An old screen switches on as a bright line that opens up, and off as a line that shrinks to a
    // dot. Played backwards, one is the other.
    const switchScreen = (isOn) => monitor.animate(
        [
            { transform: "scale(.004, .004)", filter: "brightness(9)" },
            { transform: "scale(1, .004)", filter: "brightness(9)", offset: 0.45 },
            { transform: "scale(1, 1)", filter: "brightness(1)" },
        ],
        { duration: 420, easing: "ease-in-out", direction: isOn ? "normal" : "reverse", fill: "backwards" },
    ).finished;

    // Turns a side a quarter: until you see only its edge, or from its edge until it faces you. The
    // middle of the turn is the middle of what is on the screen, not of the whole long page.
    const turn = (side, from, to, easing) => {
        const middle = side === sides.front ? `50% ${scrollY + innerHeight / 2}px` : "50% 50%";
        const pose = (angle) => {
            const size = angle ? 0.8 : 1;
            return `perspective(1600px) rotateY(${angle}deg) scale(${size})`;
        };
        return side.animate(
            { transform: [pose(from), pose(to)], transformOrigin: [middle, middle] },
            { duration: 420, easing }).finished;
    };

    // Shows one side and hides the other.
    const show = (side) => {
        shown = side;
        for (const [name, part] of Object.entries(sides)) part.hidden = name !== side;
        document.title = titles[side];
        one("#pi").href = side === "debug" ? "#top" : "#debug";
        if (side === "debug") return;

        // Back on the front, go to the place that the address names, or else to the top.
        const place = document.getElementById(location.hash.slice(1));
        scrollTo({ top: 0, behavior: "instant" });
        if (place && place.id !== "top") place.scrollIntoView({ behavior: "instant" });
    };

    // Turns the page over if the address asks for the other side. The π is a link to "#debug", so
    // the browser's Back button works too.
    let isTurning = false;
    const flip = async () => {
        const side = location.hash === "#debug" ? "debug" : "front";
        if (side === shown || isTurning) return;

        if (isCalm()) {
            show(side);
            if (side === "debug") start();
            return;
        }

        // Behind the page, while it turns, is a dark room.
        isTurning = true;
        const room = document.body.style;
        room.background = "#14110f";

        if (side === "debug") {
            await turn(sides.front, 0, 90, "ease-in");
            show("debug");
            boot.hidden = false;
            boot.textContent = "";
            await Promise.all([turn(sides.debug, -90, 0, "ease-out"), switchScreen(true)]);
            start();
        } else {
            // Stop a start that is still going on, and switch the screen off.
            startNumber += 1;
            await switchScreen(false);
            show("front");
            await turn(sides.front, 90, 0, "ease-out");
        }
        room.background = "";

        // The address may have changed again in the meantime.
        isTurning = false;
        flip();
    };
    addEventListener("hashchange", flip);

    // The first lines of the log, and one more each time the browser gets another size. The timer
    // waits until the size has stayed the same for a moment.
    write(`Opened. Language: ${navigator.language}`);
    write(`Display: ${label(screen.width, screen.height)}`);
    write(`Page: ${label(innerWidth, innerHeight)}`);
    let timer;
    addEventListener("resize", () => {
        clearTimeout(timer);
        timer = setTimeout(() => {
            write(`Page: resized to ${label(innerWidth, innerHeight)}`);
            if (shown === "debug" && !isPhone()) {
                for (const win of windows) move(win, win.offsetLeft, win.offsetTop);
            }
        }, 200);
    });

    // Someone may have opened a link straight to the secret side.
    if (location.hash === "#debug") {
        show("debug");

        // Safari can get here before it has read "debug.css". Then nothing has its size yet, and the
        // windows would end up in the wrong places. "load" comes when all files are in.
        boot.hidden = false;
        if (document.readyState === "complete") start();
        else addEventListener("load", start, { once: true });
    }
}
