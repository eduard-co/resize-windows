# Architecture

```
Sources/ResizeWindowsCore   Finding and resizing windows, presets, geometry. No UI.
Sources/ResizeWindows       The SwiftUI app.
Tests/ResizeWindowsCoreTests
Resources/Info.plist        Copied into the app bundle.
scripts/build-app.sh        Turns the built executable into a signed .app.
```

## Flow

1. `ContentView` shows `PermissionView` until Accessibility access is granted.
2. `AppModel.refresh()` asks the window manager for a list of `WindowInfo`. This happens on launch,
   each time the app becomes active, and on Command-R.
3. Choosing a size calls `AppModel.resizeSelectedWindow(to:)`, which reports the resulting size.

`AppModel` depends on the `WindowManaging` protocol, so the UI doesn't know about the Accessibility
API. The menu bar entry can share the same `AppModel`.

## Decisions

**Accessibility API for listing as well as resizing.** `CGWindowListCopyWindowInfo` would also see
windows on other Spaces, but it needs Screen Recording access to give titles, and it can't resize.
Using one API means one permission and no guessing which entries match.

**No App Sandbox.** A sandboxed app can't control other apps' windows this way. That rules out the
Mac App Store, so distribution will be a notarized download.

**`AccessibilityWindowManager` is an actor.** Accessibility calls block until the other app answers.
The actor keeps them off the main thread, and a timeout limits the wait for an app that hangs. This
app skips its own windows, since those calls would need the main thread.

**Coordinates.** The Accessibility API puts the origin at the top left of the primary display, and
AppKit at the bottom left. `ScreenGeometry` works only in the former; screens are converted once, in
`AccessibilityWindowManager.displays()`.
