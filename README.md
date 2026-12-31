<img src="docs/icon.png" width="128" alt="Resize Windows icon">

# Resize Windows

A small Mac app that gives any open window an exact size. Pick a window from the list, pick a
resolution, and the window is resized. Useful for screenshots, screen recordings and checking
layouts. See it at <https://eduard-co.github.io/resize-windows>.

> Early version. The window list, resizing and a basic menu bar entry are in place.

## What it does

- Lists the open windows of every app that appears in the Dock, with their current size,
  and keeps the list up to date by itself.
- Offers common resolutions in three aspect ratios:

  | Ratio | Sizes |
  | --- | --- |
  | 4:3 | 640 × 480, 800 × 600, 1024 × 768, 1152 × 864, 1280 × 960, 1400 × 1050, 1600 × 1200, 2048 × 1536 |
  | 16:9 | 960 × 540, 1024 × 576, 1280 × 720, 1366 × 768, 1600 × 900, 1920 × 1080, 2560 × 1440, 3840 × 2160 |
  | 16:10 | 1024 × 640, 1280 × 800, 1440 × 900, 1680 × 1050, 1920 × 1200, 2560 × 1600, 2880 × 1800 |

- Keeps up to 8 sizes of your own beside them, and hides the ones you never use. Choose them in
  **Settings > Sizes**.
- Previews a size on a small picture of your display when you point at it.
- Takes a custom width and height, and remembers the last one you typed.
- Centers the window on its display as it resizes. Turn this off with the checkbox under the list,
  and the window stays as close as possible to where it was.
- Keeps the resized window on its display, and marks the sizes that are larger than the screen.
- Stays in the menu bar when you close its window, and shows a Dock icon only while the window is
  visible. Click the menu bar icon to resize a window, reopen the app's window, open the settings or
  quit.
- Remembers where your windows are for each set of displays, if you turn on **Remember windows per
  display** in **Settings > Displays**. Unplug your monitor and the windows go to their places on the MacBook;
  plug it back in and they return to the monitor. The MacBook alone, a monitor alone and both
  together each have their own layout.
- Opens when you log in, if you turn on **Open at login** in **Settings > General**. It then starts
  with only its menu bar icon. You can also have it start that way every time.
- Offers the same sizes for the selected window in the **Resize** menu at the top of the screen.
- Adds a Safari button that gives the web page itself an exact size. See
  [Safari button](#safari-button).
- Speaks English and Romanian, following the language of your Mac.
- Tells you the size the window really got, because apps can enforce their own limits.

## Install

There is no download yet, so build it from source. You need Xcode 27 or later. The app itself runs
on macOS 26 or later.

1. Clone this repository and open `Resize Windows.xcodeproj` in Xcode.
2. Select the **Resize Windows** target and choose your own team under **Signing & Capabilities**.
3. Press **Run**.

### Accessibility access

macOS only lets an app see and resize other apps' windows once you allow it. On first launch, click
**Open System Settings** and turn on **Resize Windows** under Privacy & Security > Accessibility.
The app notices the change by itself.

The app makes no network requests and saves only its own settings.

### Safari button

The app comes with a Safari extension. Its toolbar button resizes the page instead of the window: it
makes the window larger than the size you pick by exactly the space Safari's own bars take.

1. Open Resize Windows once.
2. In Safari, turn on **Resize Windows** under Safari > Settings > Extensions.
3. Click the new button in the toolbar and pick a size.

**Settings > General** in the app shows whether the button is on. The button offers the sizes you
chose under **Settings > Sizes**.

If it isn't in the list, turn on **Show features for web developers** under Safari > Settings >
Advanced, then **Allow unsigned extensions** under Developer.

## Good to know

- **Sizes are in points**, the unit macOS uses for windows. On a Retina display, a 1280 × 720 window
  is 2560 × 1440 pixels in a screenshot.
- **Windows on other Spaces** are usually missing from the list, because macOS doesn't report them.
  They appear once you switch to that Space.
- **Window layouts** are kept in memory only. They are forgotten when you quit the app, restart the
  Mac or close the window. With a set of displays it hasn't seen before, the app leaves windows where
  macOS puts them and only shrinks those that don't fit.
- **Full-screen windows** can't be resized until they leave full screen.
- **Open at login** belongs to the copy of the app you turned it on in. Put the app in your
  Applications folder first. You can also change it in System Settings, under Login Items.
- **The Safari button works at 100% zoom only**, and not in full screen. The page can't be larger
  than your screen minus Safari's bars, or narrower than Safari lets its windows get.
- **Some windows end up at a different size** than you asked for. Apps set their own minimum and
  maximum, and terminals often snap to whole characters.

## Roadmap

- [x] List open windows and resize one to a preset
- [x] Menu bar entry to open and quit the app
- [x] Resize from the menu bar
- [x] App icon
- [x] Safari button that resizes the page
- [x] Window layouts for each set of displays
- [x] Settings window, with your own sizes
- [ ] Signed and notarized download

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for building and testing, and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the code is organized.
