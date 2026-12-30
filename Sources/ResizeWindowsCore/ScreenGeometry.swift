import CoreGraphics

/// Pure geometry, in the coordinate space the Accessibility API uses: the origin is the
/// top-left corner of the primary display and y grows downwards.
public enum ScreenGeometry {
    /// Converts a rect from AppKit coordinates (origin bottom-left, y up).
    public static func flipped(_ rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryDisplayHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// The display showing most of the window, or the first one if the window is off-screen.
    public static func display(for window: CGRect, in displays: [CGRect]) -> CGRect? {
        func overlap(_ display: CGRect) -> CGFloat {
            let shared = display.intersection(window)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        guard var best = displays.first else { return nil }
        for display in displays.dropFirst() where overlap(display) > overlap(best) {
            best = display
        }
        return best
    }

    /// Where to put a window of `size` so that it stays as close as possible to `origin` while
    /// being fully visible. A window too big for the display is aligned to its top-left corner,
    /// which keeps the title bar reachable.
    public static func origin(for size: CGSize, near origin: CGPoint, in display: CGRect) -> CGPoint {
        CGPoint(
            x: max(display.minX, min(origin.x, display.maxX - size.width)),
            y: max(display.minY, min(origin.y, display.maxY - size.height))
        )
    }
}
