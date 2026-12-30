// The line between the list of windows and the right side. Dragging it makes the list wider or
// narrower. You can't see anything from this file on the screen: it is an invisible strip that lies
// on top of the line and notices the mouse.

// AppKit is Apple's older toolkit for Mac apps. SwiftUI is the newer one, which draws the views.
import AppKit
import SwiftUI

/// The invisible strip. ContentView.swift puts it in the right place.
struct ListWidthHandle: View {
    /// How wide the list is. A "binding" is a value shared with the view around this one, so that
    /// both can read and change it.
    @Binding var width: Double

    /// The narrowest and the widest that the list can be.
    let allowed: ClosedRange<Double>

    /// The strip, and what VoiceOver says about it. VoiceOver reads the screen aloud for people who
    /// can't see it well. They can't drag, so they get two actions instead: wider and narrower.
    var body: some View {
        DragStrip(width: $width, allowed: allowed)
            .accessibilityElement()
            .accessibilityLabel("Width of the window list")
            .accessibilityValue(Text(verbatim: String(Int(width.limited(to: allowed)))))
            .accessibilityAdjustableAction { direction in
                let step: Double = direction == .increment ? 20 : -20
                width = (width.limited(to: allowed) + step).limited(to: allowed)
            }
    }
}

/// An "extension" adds something new to code that already exists, here to numbers.
extension Double {
    /// The same number, or the nearest one that is allowed.
    func limited(to allowed: ClosedRange<Double>) -> Double {
        min(max(self, allowed.lowerBound), allowed.upperBound)
    }
}

/// The part that notices the mouse. In SwiftUI, a drag at this spot would move the whole window or
/// go to the line underneath, so this uses AppKit.
private struct DragStrip: NSViewRepresentable {
    /// The same two values as above.
    @Binding var width: Double
    let allowed: ClosedRange<Double>

    /// SwiftUI asks for the view once, and then shows it.
    func makeNSView(context: Context) -> StripView { StripView() }

    /// SwiftUI calls this at the start and after every change. It gives the view the newest values.
    func updateNSView(_ view: StripView, context: Context) {
        view.width = $width
        view.allowed = allowed
    }

    /// The invisible view itself, made with AppKit. macOS calls most of the functions in it.
    final class StripView: NSView {
        /// The list's width, and how far it can go. SwiftUI fills these in right away.
        var width = Binding.constant(0.0)
        var allowed = 0.0...0.0

        /// Where the pointer was and how wide the list was when the drag began, and the widest that
        /// this drag can make it. It is empty when nobody is dragging.
        private var start: (pointer: Double, width: Double, widest: Double)?

        /// Dragging here must not move the whole window.
        override var mouseDownCanMoveWindow: Bool { false }

        /// Dragging works right away, even if another app is in front.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        /// Shows the pointer with two arrows while it is on the strip.
        override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }

        /// The mouse button went down: remember how everything was.
        override func mouseDown(with event: NSEvent) {
            guard let window, let screen = window.screen else { return }

            // The window grows to the right. This is how far it can go before it leaves the screen.
            let room = max(0, screen.visibleFrame.maxX - window.frame.maxX)

            // The saved width could be one that isn't allowed, so start from the nearest one that is.
            let current = width.wrappedValue.limited(to: allowed)
            start = (pointer(event), current, current + room)
        }

        /// The mouse moved with the button down: the list's edge follows the pointer.
        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }

            let wanted = start.width + pointer(event) - start.pointer
            let new = min(wanted, start.widest).rounded(.down).limited(to: allowed)
            if new != width.wrappedValue { width.wrappedValue = new }
        }

        /// The mouse button came up: the drag is over.
        override func mouseUp(with event: NSEvent) { start = nil }

        /// How far the pointer is from the left side of the screen. Measuring from our own window
        /// would go wrong if that moved during the drag.
        private func pointer(_ event: NSEvent) -> Double {
            Double(window?.convertPoint(toScreen: event.locationInWindow).x ?? 0)
        }
    }
}
