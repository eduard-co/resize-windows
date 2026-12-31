# Contributing

Open `Resize Windows.xcodeproj` in Xcode 27 or later; older versions can't read the project format.
There are no dependencies.

Choose your own team for every target under **Signing & Capabilities**, then press Run (Command-R).
Please leave the team change out of your commits.

New files in the `Resize Windows`, `Resize WindowsTests` and `Safari Extension` folders join their
target automatically.

## The Debug build

Pressing Run builds **Resize Windows Dev**, a separate app for developers. It has an orange icon, a
hammer in the menu bar, and its own settings, Accessibility access and Safari extension, so it can run
next to the normal app. Its **Debug** menu can:

- show a live log of what the app sees and does, and how long each scan takes
- pretend that a monitor was plugged in or unplugged
- show the permission screen
- switch the language
- reset all settings

Changing the language or resetting starts the app again, outside Xcode. The log also goes to the
Console app, under the subsystem `com.eduard-co.resize-windows.dev`.

The code is in `Resize Windows/Debug`, and none of it is in the Release build. Give new files there a
name that starts with `Debug`, and put `#if DEBUG` around their code. Their text is English only, so
use `Text(verbatim:)` or a `String`, which keeps it out of the translations.

## Accessibility access and rebuilding

macOS ties Accessibility access to the app's signature. If you sign with a team, access should
survive a rebuild. If you use **Sign to Run Locally**, the signature changes with every build, and
access can stop working even though its switch still looks on. Reset it and allow the app again:

```sh
tccutil reset Accessibility com.eduard-co.resize-windows.dev
```

## Tests

Press Command-U in Xcode, or run:

```sh
xcodebuild test -project "Resize Windows.xcodeproj" -scheme "Resize Windows"
```

One extra test resizes a real TextEdit window. It is off by default, because it needs Accessibility
access for Resize Windows Dev, which hosts the tests. To include it:

```sh
TEST_RUNNER_LIVE_WINDOW_TESTS=1 xcodebuild test -project "Resize Windows.xcodeproj" -scheme "Resize Windows"
```

The Safari button has its own tests. They need [Node](https://nodejs.org) 22 or later, but not Safari:

```sh
node --test "Safari ExtensionTests/"*.mjs
```

## Adding a resolution

Add it to `AspectRatio.resolutions` in `Resize Windows/Windows/Resolution.swift`, in size order, and
to the table in the README. The tests check the order and the ratio.
Add it to `Safari Extension/Resources/sizes.js` too, for the Safari button.
If the longest column gets longer, also add 28 to `minimumHeight` in `ContentView.swift`.

## Settings and the shared folder

The app leaves the person's sizes in an app group folder for the Safari button. The group's name
starts with your team, so it needs no setup. If you use **Sign to Run Locally**, there is no team and
no folder, and the button shows the ready-made sizes.

## Text and languages

All text lives in `Resize Windows/Localizable.xcstrings`, with English as the source. Building in
the Xcode app adds new text to it, as long as the code uses a literal in a SwiftUI view or
`String(localized:)`; `xcodebuild` doesn't. Add the Romanian in the same commit; a test fails if any
is missing. The test reads the file through the link `Resize WindowsTests/Catalog.json`.

Pass numbers into text as `String(number)`, so that sizes and codes don't get thousands separators.
The exception is a count that changes the words around it, such as "%lld windows". Pass the number
itself, and use **Vary by Plural** in Xcode for every language.

To add a language, open the file in Xcode, click **+** at the bottom of its sidebar and translate
every entry. Use the names Apple uses in that language for macOS screens and commands, then add the
language to `LocalizationTests`.

The Safari button's text is in `Safari Extension/Resources/_locales`, with one folder per language.
Add new text to every folder; a test compares them.

## Landing page

The page at <https://eduard-co.github.io/resize-windows> is the folder `website/site`: plain HTML, CSS
and JavaScript, without a build step. Open `index.html` in a browser to see it. A push to `main` that
changes it also publishes it.

Update the page in the same commit as the app when you:

- add, change or remove something that the page describes;
- change the sizes: `script.js` has its own copy;
- change the oldest supported macOS or Xcode;
- change how the main window or the menu bar pop-up looks: retake the screenshots.

The screenshots show the real app with made-up windows, so that nobody's own windows end up online.
This builds a separate demo copy, shows it for a moment, and replaces the pictures in
`website/site/images`:

```sh
website/screenshots/take-screenshots.sh
```

Then make the picture for shared links again; `website/screenshots/share.html` says how.

The small π in the corner turns the page over to a secret side: `debug.css`, `debug.js` and the end of
`index.html`. It shows the Debug build. Its live log and Debug menu are copies made of text, so change
them there when the real ones change. Take its pictures again when the main window or the orange icon
changes. This also takes a picture of the log to compare the copy with:

```sh
website/screenshots/take-debug-screenshots.sh
```

A test compares the page's sizes and macOS version with the app and looks for missing pictures. It
also runs before each publish. If it fails, the old page stays online.

```sh
node --test "website/"*.mjs
```

## Comments

Comments are written for someone who knows only the very basics of programming:

- Start each file with a few plain sentences on what it is for.
- Put `///` above each type, function and property to say what it is. Use `//` inside the code to
  say what the next step does and why.
- Explain a Swift or macOS term in a few words the first time it appears in a file.
- Leave a blank line before a comment that follows code, and none between a comment and the code it
  explains. Right after an opening bracket, no blank line is needed.
- Leave a blank line between separate blocks of code too, even where there is no comment.
- Skip what the code already says in plain English.
