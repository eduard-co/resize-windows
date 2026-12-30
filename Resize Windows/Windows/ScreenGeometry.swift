// This file does the sums about where windows go on the screen. It never moves a window itself:
// numbers go in, numbers come out. That also makes it easy to test.
//
// Picture the screen as a sheet of squared paper. Every place on it has two numbers:
//   x   how far it is from the left edge
//   y   how far it is from the top edge, so a bigger y is further DOWN
// The corner where both are 0 is the top left of the main display.
//
// A few names come up again and again. For a rectangle, minX is its left edge, maxX its right
// edge and midX its middle. minY is its top, maxY its bottom and midY its middle.

import CoreGraphics

/// The sums, kept together under one name.
///
/// An "enum" is normally a list of choices. This one has none and is only used as a named box.
/// "nonisolated" means that any part of the app may use it, not only the part that draws the
/// screen.
nonisolated enum ScreenGeometry {
    /// Turns a rectangle the right way up.
    ///
    /// macOS has two ways of measuring height. One part of it (AppKit) starts at the bottom of
    /// the screen and counts up. The part that moves windows starts at the top and counts down.
    /// This changes the first kind into the second.
    static func flipped(_ rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            // Left and right are the same in both.
            x: rect.minX,

            // In AppKit, maxY is the rectangle's top edge, measured from the bottom of the
            // screen. Taking it away from the screen's height leaves the distance from the top.
            y: primaryDisplayHeight - rect.maxY,

            // Turning it over doesn't change how big it is.
            width: rect.width,
            height: rect.height
        )
    }

    /// The display showing most of the window, or the first one if the window is off-screen.
    /// This matters when someone has two or more displays and a window sits across them.
    /// The answer is nil, meaning "nothing", only if there are no displays at all.
    static func display(for window: CGRect, in displays: [Display]) -> Display? {
        // A small helper: how much of the window is on this display?
        func overlap(_ display: Display) -> CGFloat {
            // The part that the window and the display share. "visibleFrame" is the display
            // without the menu bar and the Dock.
            let shared = display.visibleFrame.intersection(window)

            // If they don't touch, that is 0. Otherwise it is the area: width times height.
            return shared.isNull ? 0 : shared.width * shared.height
        }

        // Start by saying the first display is the best one. If there is none, give up.
        guard var best = displays.first else { return nil }

        // Go through the others. Whenever one shows more of the window, it becomes the best.
        for display in displays.dropFirst() where overlap(display) > overlap(best) {
            best = display
        }

        return best
    }

    /// Where a window ends up when it gets a new size: its place and its size in one rectangle.
    /// This only picks the right sum. The two sums themselves are the functions below.
    static func frame(
        for size: CGSize, near origin: CGPoint, in display: CGRect, centered: Bool
    ) -> CGRect {
        // "a ? b : c" is a short way to write: if a, then b, otherwise c.
        let origin = centered
            ? centeredOrigin(for: size, in: display)
            : self.origin(for: size, near: origin, in: display)
        return CGRect(origin: origin, size: size)
    }

    /// Makes a window that is too big for the display just small enough, and moves it so that all of
    /// it is visible. The answer is nil ("nothing") if the window already fits.
    static func shrunk(_ window: CGRect, toFit display: CGRect) -> CGRect? {
        // "||" means "or".
        guard window.width > display.width || window.height > display.height else { return nil }

        let size = CGSize(
            width: min(window.width, display.width), height: min(window.height, display.height))
        return frame(for: size, near: window.origin, in: display, centered: false)
    }

    /// Where to put a window of `size` so that it stays as close as possible to `origin`, which is
    /// where its top-left corner is now, while being fully visible. A window too big for the
    /// display is aligned to its top-left corner, which keeps the title bar reachable.
    static func origin(for size: CGSize, near origin: CGPoint, in display: CGRect) -> CGPoint {
        CGPoint(
            // "min" picks the smaller of two numbers, and "max" the bigger.
            // display.maxX - size.width is the furthest right the window can start without
            // sticking out. "min" keeps it from going past that, and then "max" keeps it from
            // going past the left edge.
            x: max(display.minX, min(origin.x, display.maxX - size.width)),

            // The same again, for the bottom and the top.
            y: max(display.minY, min(origin.y, display.maxY - size.height))
        )
    }

    /// Where to put a window of `size` to center it. A window too big for the display is aligned
    /// to its top-left corner instead.
    static func centeredOrigin(for size: CGSize, in display: CGRect) -> CGPoint {
        CGPoint(
            // Go to the middle of the display, then back by half the window's width. Now there is
            // as much space on the left as on the right. "rounded" gives a whole number, and
            // "max" keeps a window that is too big from starting off the screen.
            x: max(display.minX, (display.midX - size.width / 2).rounded()),

            // The same again, from top to bottom.
            y: max(display.minY, (display.midY - size.height / 2).rounded())
        )
    }
}
