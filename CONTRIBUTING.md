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
