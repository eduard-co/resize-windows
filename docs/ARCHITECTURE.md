# Architecture

```
Resize Windows/
  MyApp.swift         The app, its main window and Dock icon.
  MenuBarController.swift  The menu bar icon, and opening and closing its pop-up.
  AppModel.swift      State shared by the views.
  LoginItem.swift     Opening the app at login.
  SettingsWindow.swift  The settings window and its tabs.
  SizeStorage.swift   Saving the list of sizes, and sharing it with the Safari button.
  SafariButton.swift  Whether the Safari button is on.
  LayoutKeeper.swift  Restoring windows when displays are connected or disconnected.
  ContentView.swift   Switches between the permission screen and the window list.
  Views/              The other SwiftUI views. The settings are in Views/Settings/.
  Debug/              Extras for developers: the Debug menu and live log. Not in the Release build.
  Windows/            Finding and resizing windows, presets, geometry. No UI.
Resize WindowsTests/  Unit tests, hosted by the app.
Safari Extension/     The Safari button. Embedded in the app.
  Resources/          What Safari runs: the panel, the resizing, texts and images.
Safari ExtensionTests/  Tests for the Safari button. They run in Node, not in Xcode.
```

## Flow

1. `ContentView` shows `PermissionView` until Accessibility access is granted.
2. `AppModel.refresh()` asks the window manager for a list of `WindowInfo`. `watchWindows()`
   repeats this every second while the app's window is visible, because macOS has no single
   notification for windows opening, closing, moving and being renamed across all apps.
3. Choosing a size calls `AppModel.resizeSelectedWindow(to:)`, which reports the resulting size.

`AppModel` depends on the `WindowManaging` protocol, so the UI doesn't know about the Accessibility
API. The main window and the menu bar pop-up share one `AppModel`, so a window picked in one is also
picked in the other.

## Window layouts

`LayoutKeeper` runs only while its setting is on. Every two seconds it does one step:

1. Normally it records where each window is, under the current `DisplaySetup`: the ids and sizes of
   the connected displays. Places are relative to the display, so rearranging displays is harmless.
2. When Core Graphics announces a display change, it stops recording. Once the displays have been
   quiet for two seconds, it moves the windows to the places recorded for the new setup.

It publishes the setups it knows as `remembered`, which the Displays tab shows.

## Sizes

`AspectRatio.resolutions` holds the ready-made sizes. `SizeList` holds the person's own sizes and the
ready-made ones that are hidden, and gives the columns to show. `AppModel.sizes` is the one copy that
every view uses. It stores hidden sizes and not visible ones, so new presets show up by themselves.

## Safari button

1. `popup.js` shows the page's size and the list of sizes, and sends your choice to `background.js`.
   Safari may close the panel while the window changes, so the work happens in the background. If the
   background script doesn't answer, the panel does it.
2. `resize.js` measures the page and its window, makes the window larger by the difference, waits for
   the page to follow, and measures again. If Safari's bars changed too, it corrects the size.

The extension has its own copy of the ready-made sizes in `sizes.js`, and a test compares them with
`Resolution.swift`. Own and hidden sizes come from the app: `SizeStorage` writes them to `sizes.json`
in an app group folder, and each time the panel opens, `SafariWebExtensionHandler` reads that file and
answers. The app doesn't have to be running. Without an answer, the panel shows the ready-made sizes.

## Decisions

**The Safari button measures inside the page.** It asks for `activeTab` and `scripting`, which give
access to a tab only after a click on the button. The page's own `innerWidth` and `innerHeight` are
what a website sees. Where Safari doesn't allow scripts, it uses the tab's size instead.

**The extension is sandboxed, the app isn't.** Safari requires it for extensions.

**An `NSStatusItem` with its own panel instead of `MenuBarExtra`.** `MenuBarExtra` has no way to make
its window grow out of the icon. The panel is transparent and larger than the pop-up, so SwiftUI can
animate size and shape without resizing a window. On macOS 27 it opens and closes through the status
item's expanded interface session.

**An AppKit window for the settings.** SwiftUI's `Settings` scene can only be opened from inside a
SwiftUI scene, and the pop-up isn't in one. `NSTabViewController` gives the standard toolbar tabs.

**The app group's name starts with the team.** Such a group needs no provisioning profile and doesn't
make macOS ask about data from other apps. Debug and Release use different groups.

**macOS keeps the "Open at login" setting.** The app reads `SMAppService.mainApp.status` instead of
saving its own copy, because the setting can also be changed in System Settings. At login, macOS
marks the event that opens the app, and `AppDelegate` then leaves the main window closed.

**Layouts are recorded all the time, not when a display goes away.** By then macOS may have moved the
windows. A recording counts only once the next one is taken without a display change in between, so
one that caught windows in motion is dropped.

**Windows on other Spaces keep their id.** Apps leave them out of their window list, but the
`AXUIElement` found earlier stays valid until the window closes. `AccessibilityWindowManager` keeps
those elements, and `LayoutKeeper` retries the ones it couldn't move when they are listed again.

**No `LSUIElement`.** It would remove the Dock icon that shows for a fraction of a second at login,
but on macOS 27 the menu bar then stays with the previous app after a normal start.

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
