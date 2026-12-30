// Draws the small picture of the screen in the main window.
//
// The idea is the same as a map: everything is drawn smaller by the same amount. If the picture is
// 300 wide and the real screen is 1500 wide, everything in it is drawn at 300 / 1500 = 0.2 of its
// real size. In the code that number is called "scale".

// AppKit is Apple's older toolkit for Mac apps. It knows about screens and system colors.
import AppKit

// SwiftUI is the newer one, which draws the views.
import SwiftUI

/// A small picture of a display, to scale, with a window on it and where a new size would put it.
struct DisplayPreview: View {
    /// The real screen that is being drawn.
    var display = Display.main

    /// Where the window is now, and where it would go. A "CGRect" is a rectangle: a position and a
    /// size. The "?" means it can be missing, and then it isn't drawn.
    var window: CGRect?
    var target: CGRect?

    /// True if the window fills the whole screen. Then there is no menu bar to draw.
    var isFullScreen = false

    /// True for people who asked their Mac to avoid moving things around.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How thick the dark frame around the screen is.
    static let border: CGFloat = 5

    /// The whole picture, drawn from back to front.
    var body: some View {
        // "GeometryReader" tells us how much room the picture gets. The lines after its closing
        // brace round the corners and draw the dark frame around the screen.
        GeometryReader { geometry in
            let scale = geometry.size.width / display.frame.width

            // "ZStack" puts things on top of each other, like sheets of paper. The first is at the
            // bottom. The ".animation" lines after it make things slide to a new place in 0.15
            // seconds instead of jumping there.
            ZStack(alignment: .topLeading) {
                desktop

                // The menu bar: a light strip at the top.
                if !isFullScreen {
                    Rectangle()
                        .fill(.white.opacity(0.3))
                        .frame(height: max(0, display.visibleFrame.minY - display.frame.minY) * scale)
                }

                // A see-through sheet behind the window, where the window would go.
                if let target {
                    outline.fill(.white.opacity(0.25)).placed(at: local(target, scale))
                }

                // The window itself.
                if let window {
                    MiniatureWindow(isFullScreen: isFullScreen).placed(at: local(window, scale))
                }

                if let target {
                    // Two colors, to stand out from both the desktop and the window.
                    outline.strokeBorder(.white, lineWidth: 3)
                        .overlay(outline.strokeBorder(Color.strongAccent, lineWidth: 1.5))
                        .placed(at: local(target, scale))

                    label(for: target).placed(
                        at: local(target.intersection(display.frame), scale), alignment: .bottomTrailing)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: target)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: window)
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

        // The screen itself gets the shape of the real one. This has to come before the dark frame
        // is added. Otherwise the two together get that shape, and the bottom of the screen is cut
        // off.
        .aspectRatio(display.frame.width / display.frame.height, contentMode: .fit)
        .padding(Self.border)
        .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityHidden(true)
    }

    /// The shape of a window: a rectangle with round corners.
    private var outline: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    /// The background: the Mac's accent color, a bit lighter at the top and darker at the bottom.
    private var desktop: some View {
        Color.accentColor.overlay(
            LinearGradient(
                colors: [.white.opacity(0.35), .clear, .black.opacity(0.12)],
                startPoint: .top, endPoint: .bottom))
    }

    /// The small tag with the new size in it.
    private func label(for target: CGRect) -> some View {
        // The thin layer of black makes white text readable on every accent color, even yellow.
        let background = Color.strongAccent.overlay(.black.opacity(0.3))

        return Text(Resolution(target.size).label)
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(6)
    }

    /// Turns a place on the real screen into a place in the picture: first measure from the
    /// screen's own corner, then shrink by the scale.
    private func local(_ rect: CGRect, _ scale: CGFloat) -> CGRect {
        CGRect(
            x: (rect.minX - display.frame.minX) * scale,
            y: (rect.minY - display.frame.minY) * scale,
            width: rect.width * scale,
            height: rect.height * scale)
    }
}

/// An "extension" adds something to code that already exists. This one adds a ready-made example.
extension DisplayPreview {
    /// Shows what the app does, for when there is no real window to show.
    static var example: DisplayPreview {
        let display = Display.main

        func centered(_ share: CGFloat) -> CGRect {
            let size = CGSize(
                width: (display.visibleFrame.width * share).rounded(),
                height: (display.visibleFrame.height * share).rounded())
            return CGRect(
                origin: ScreenGeometry.centeredOrigin(for: size, in: display.visibleFrame), size: size)
        }

        return DisplayPreview(display: display, window: centered(0.5), target: centered(0.75))
    }
}

/// And this one teaches "Display", from WindowManaging.swift, how to find the main display.
extension Display {
    /// The display with the active window, moved to the origin because only its shape matters.
    /// "static" means it belongs to the idea of a display, not to one display, so any code can ask
    /// for "Display.main".
    static var main: Display {
        guard let screen = NSScreen.main else {
            // No screen found, which is very rare. Make up an ordinary one.
            let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)
            return Display(frame: frame, visibleFrame: frame)
        }

        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY

        return Display(
            frame: CGRect(origin: .zero, size: screen.frame.size),
            visibleFrame: CGRect(origin: CGPoint(x: 0, y: menuBar), size: screen.visibleFrame.size))
    }
}

/// A color that the preview and the menu bar pop-up share.
extension Color {
    /// The accent color as the Mac uses it for selected rows, which is a bit darker.
    static let strongAccent = Color(nsColor: .selectedContentBackgroundColor)
}

/// A tiny made-up window: three colored buttons and a few lines that stand for text.
private struct MiniatureWindow: View {
    /// Windows in full screen have no round corners.
    let isFullScreen: Bool

    /// An almost white background, with the buttons and the lines on top of it.
    var body: some View {
        Color(white: 0.98)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 3) {
                        ForEach([Color.red, .yellow, .green], id: \.self) {
                            Circle().fill($0).frame(width: 5, height: 5)
                        }
                    }
                    .padding(.bottom, 5)

                    line(0.42, opacity: 0.3)
                    line(0.68, opacity: 0.18)
                    line(0.55, opacity: 0.18)
                }
                .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: isFullScreen ? 0 : 7, style: .continuous))

            // Turn it into one flat picture. Otherwise the glass of the menu bar pop-up makes the
            // three buttons almost white in dark mode.
            .drawingGroup()
            .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
    }

    /// One line of pretend text. "share" is how much of the width it fills: 0.5 is half.
    private func line(_ share: CGFloat, opacity: Double) -> some View {
        Capsule()
            .fill(Color.accentColor.opacity(opacity))
            .frame(height: 5)
            .scaleEffect(x: share, anchor: .leading)
    }
}

/// This one adds something to every view, but only for the code in this file.
extension View {
    /// A shortcut to put a view at an exact place with an exact size. "max(0, …)" makes sure the
    /// size is never below zero, which would be an error.
    fileprivate func placed(at rect: CGRect, alignment: Alignment = .center) -> some View {
        frame(width: max(0, rect.width), height: max(0, rect.height), alignment: alignment)
            .offset(x: rect.minX, y: rect.minY)
    }
}
