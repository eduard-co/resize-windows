# Contributing

Open `Resize Windows.xcodeproj` in Xcode 27 or later; older versions can't read the project format.
There are no dependencies.

Choose your own team for both targets under **Signing & Capabilities**, then press Run (Command-R).
Please leave the team change out of your commits.

New files in the `Resize Windows` and `Resize WindowsTests` folders join their target automatically.

## Accessibility access and rebuilding

macOS ties Accessibility access to the app's signature. If you sign with a team, access should
survive a rebuild. If you use **Sign to Run Locally**, the signature changes with every build, and
access can stop working even though its switch still looks on. Reset it and allow the app again:

```sh
tccutil reset Accessibility com.eduard-co.resize-windows
```

## Tests

Press Command-U in Xcode, or run:

```sh
xcodebuild test -project "Resize Windows.xcodeproj" -scheme "Resize Windows"
```

One extra test resizes a real TextEdit window. It is off by default, because it needs Accessibility
access for Resize Windows, which hosts the tests. To include it:

```sh
TEST_RUNNER_LIVE_WINDOW_TESTS=1 xcodebuild test -project "Resize Windows.xcodeproj" -scheme "Resize Windows"
```

## Adding a resolution

Add it to `AspectRatio.resolutions` in `Resize Windows/Windows/Resolution.swift`, in size order, and
to the table in the README. The tests check the order and the ratio.

## Text and languages

All text lives in `Resize Windows/Localizable.xcstrings`, with English as the source. Building in
the Xcode app adds new text to it, as long as the code uses a literal in a SwiftUI view or
`String(localized:)`; `xcodebuild` doesn't. Add the Romanian in the same commit; a test fails if any
is missing. The test reads the file through the link `Resize WindowsTests/Catalog.json`.

Pass numbers into text as `String(number)`, so that sizes and codes don't get thousands separators.

To add a language, open the file in Xcode, click **+** at the bottom of its sidebar and translate
every entry. Use the names Apple uses in that language for macOS screens and commands, then add the
language to `LocalizationTests`.
