import CoreGraphics

/// Pure geometry, in the coordinate space the Accessibility API uses: the origin is the
/// top-left corner of the primary display and y grows downwards.
nonisolated enum ScreenGeometry {
    /// Converts a rect from AppKit coordinates (origin bottom-left, y up).
    static func flipped(_ rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryDisplayHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The display showing most of the window, or the first one if the window is off-screen.
    static func display(for window: CGRect, in displays: [Display]) -> Display? {
        func overlap(_ display: Display) -> CGFloat {
            let shared = display.visibleFrame.intersection(window)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        guard var best = displays.first else { return nil }
        for display in displays.dropFirst() where overlap(display) > overlap(best) {
            best = display
        }
        return best
    }

    /// Where a window ends up when it gets a new size.
    static func frame(
        for size: CGSize, near origin: CGPoint, in display: CGRect, centered: Bool
    ) -> CGRect {
        let origin = centered
            ? centeredOrigin(for: size, in: display)
            : self.origin(for: size, near: origin, in: display)
        return CGRect(origin: origin, size: size)
    }

    /// Where to put a window of `size` so that it stays as close as possible to `origin` while
    /// being fully visible. A window too big for the display is aligned to its top-left corner,
    /// which keeps the title bar reachable.
    static func origin(for size: CGSize, near origin: CGPoint, in display: CGRect) -> CGPoint {
        CGPoint(
            x: max(display.minX, min(origin.x, display.maxX - size.width)),
            y: max(display.minY, min(origin.y, display.maxY - size.height))
        )
    }

    /// Where to put a window of `size` to center it. A window too big for the display is aligned
    /// to its top-left corner instead.
    static func centeredOrigin(for size: CGSize, in display: CGRect) -> CGPoint {
        CGPoint(
            x: max(display.minX, (display.midX - size.width / 2).rounded()),
            y: max(display.minY, (display.midY - size.height / 2).rounded())
        )
    }
}
