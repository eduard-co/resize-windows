# Architecture

```
Resize Windows/
  MyApp.swift         The app, its main window, menu bar entry and Dock icon.
  AppModel.swift      State shared by the views.
  ContentView.swift   Switches between the permission screen and the window list.
  Views/              The other SwiftUI views.
  Windows/            Finding and resizing windows, presets, geometry. No UI.
Resize WindowsTests/  Unit tests, hosted by the app.
```

## Flow

1. `ContentView` shows `PermissionView` until Accessibility access is granted.
2. `AppModel.refresh()` asks the window manager for a list of `WindowInfo`. `watchWindows()`
   repeats this every second while the app's window is visible, because macOS has no single
   notification for windows opening, closing, moving and being renamed across all apps.
3. Choosing a size calls `AppModel.resizeSelectedWindow(to:)`, which reports the resulting size.

`AppModel` depends on the `WindowManaging` protocol, so the UI doesn't know about the Accessibility
API. The menu bar entry can share the same `AppModel` once it offers more than Open and Quit.

## Decisions

**Accessibility API for listing as well as resizing.** `CGWindowListCopyWindowInfo` would also see
windows on other Spaces, but it needs Screen Recording access to give titles, and it can't resize.
Using one API means one permission and no guessing which entries match.

**No App Sandbox.** A sandboxed app can't control other apps' windows this way. That rules out the
Mac App Store, so distribution will be a notarized download.

**`AccessibilityWindowManager` is an actor.** Accessibility calls block until the other app answers.
The actor keeps them off the main thread, and a timeout limits the wait for an app that hangs. This
app skips its own windows, since those calls would need the main thread.

**Main actor by default.** The project isolates code to the main actor unless it says otherwise, so
the types in `Windows/` are marked `nonisolated` to be usable from the window manager's actor.

**Coordinates.** The Accessibility API puts the origin at the top left of the primary display, and
AppKit at the bottom left. `ScreenGeometry` works only in the former; screens are converted once, in
`AccessibilityWindowManager.displays()`.
