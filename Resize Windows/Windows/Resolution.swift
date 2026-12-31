// This file knows the sizes the app offers, such as 1920 × 1080, and the three shapes they are
// sorted into. It only holds facts and does small sums. It never touches a real window.
//
// Want to add a size to the app? Add a line to one of the lists below, in order of size.
// CONTRIBUTING.md says what else to change, such as the height of the window.

import CoreGraphics
import Foundation

/// The shape of a window: how wide it is compared with how tall it is.
///
/// 4:3 means "for every 4 steps across, 3 steps down". Old televisions had that shape. 16:9 is
/// wider, like most televisions today, and 16:10 is a little taller than that, like many laptops.
///
/// An "enum" is a fixed list of choices. The words after the colon give it extra abilities:
///   String         each choice has a text that goes with it
///   CaseIterable   we can go through all the choices one by one
///   Identifiable   each choice can be told apart from the others, which lists on screen need
///   Sendable       it is safe to pass between parts of the app that work at the same time
///
/// "nonisolated" means that any part of the app may use it, not only the part that draws the
/// screen.
nonisolated enum AspectRatio: String, CaseIterable, Identifiable, Sendable {
    case fourThree = "4:3"
    case sixteenNine = "16:9"
    case sixteenTen = "16:10"

    /// What tells one shape apart from another. Its text will do, since no two are the same.
    var id: String { rawValue }

    /// The shape as a single number: the width divided by the height.
    /// The tests use it to check that the sizes below really have the shape they are listed under.
    var value: Double {
        // "switch" looks at which choice we have and picks the line that matches.
        switch self {
        case .fourThree: return 4.0 / 3.0
        case .sixteenNine: return 16.0 / 9.0
        case .sixteenTen: return 16.0 / 10.0
        }
    }

    /// The shape that a size belongs to, or the most similar one. "choices" are the shapes to pick
    /// from. Normally that is all of them. The answer is nil if there are none.
    static func closest(
        to size: Resolution, in choices: [AspectRatio] = AspectRatio.allCases
    ) -> AspectRatio? {
        // 1366 × 768 is sold as 16:9 without being exactly that. So first look for the size in the
        // lists below.
        if let exact = choices.first(where: { $0.resolutions.contains(size) }) { return exact }

        // If it isn't there, divide the width by the height and see which shape comes closest.
        // "abs" makes a difference positive, and "max" prevents dividing by zero.
        let shape = Double(size.width) / Double(max(size.height, 1))
        return choices.min { abs($0.value - shape) < abs($1.value - shape) }
    }

    /// The ready-made sizes offered for this shape, smallest first.
    /// The square brackets make a list.
    var resolutions: [Resolution] {
        switch self {
        case .fourThree:
            return [
                Resolution(640, 480),
                Resolution(800, 600),
                Resolution(1024, 768),
                Resolution(1152, 864),
                Resolution(1280, 960),
                Resolution(1400, 1050),
                Resolution(1600, 1200),
                Resolution(2048, 1536),
            ]

        case .sixteenNine:
            return [
                Resolution(960, 540),
                Resolution(1024, 576),
                Resolution(1280, 720),

                // Not exactly 16:9, but sold and used as such.
                Resolution(1366, 768),
                Resolution(1600, 900),
                Resolution(1920, 1080),
                Resolution(2560, 1440),
                Resolution(3840, 2160),
            ]

        case .sixteenTen:
            return [
                Resolution(1024, 640),
                Resolution(1280, 800),
                Resolution(1440, 900),
                Resolution(1680, 1050),
                Resolution(1920, 1200),
                Resolution(2560, 1600),
                Resolution(2880, 1800),
            ]
        }
    }
}

/// One window size: how wide and how tall.
///
/// It is measured in points, the unit macOS uses for windows. On a sharp "Retina" display, one
/// point is made of several tiny dots (pixels), so points and pixels aren't the same thing.
///
/// A "struct" is a small bundle of values that belong together. "Hashable" lets us check whether
/// two sizes are the same.
nonisolated struct Resolution: Hashable, Identifiable, Sendable {
    /// "Int" means a whole number. "let" means it never changes once it is set.
    let width: Int
    let height: Int

    // An "init" is a recipe for making a new Resolution. There are three, because a size can come
    // from three places: our lists above, a real window, or something a person typed.

    /// Makes a size from two whole numbers, as in Resolution(800, 600).
    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
    }

    /// Makes a size from the kind macOS uses. That kind can have decimals, such as 800.5, so we
    /// round to whole numbers.
    init(_ size: CGSize) {
        self.init(Int(size.width.rounded()), Int(size.height.rounded()))
    }

    /// Reads a size typed by the user. Returns nil, meaning "nothing", unless both are whole
    /// numbers in `allowed`. The "?" after init says that this recipe can fail.
    init?(width: String, height: String) {
        // "guard" checks a list of things. If even one isn't true, we stop and return nil.
        guard
            // Cut off any spaces around the text, then try to read it as a whole number.
            // This fails for things like "abc" or "12.5".
            let width = Int(width.trimmingCharacters(in: .whitespaces)),
            let height = Int(height.trimmingCharacters(in: .whitespaces)),

            // Then check that the numbers are neither far too small nor far too big.
            Self.allowed.contains(width), Self.allowed.contains(height)
        else { return nil }

        self.init(width, height)
    }

    /// The smallest and biggest number a person may type. "..." means "from here to there".
    /// Generous on purpose: apps enforce their own limits, and the result is reported anyway.
    static let allowed = 50...16_384

    /// What tells one size apart from another. Its text will do, since no two are the same.
    var id: String { label }

    /// The size as text for people to read, such as "800 × 600".
    /// Each \( ) is a gap in the text that gets filled in with a value.
    var label: String { "\(width) × \(height)" }

    /// The same size again, in the kind macOS uses.
    var size: CGSize { CGSize(width: width, height: height) }

    /// True if this size fits inside the space available on the screen.
    func fits(in available: CGSize) -> Bool {
        // Both must fit. A window that is narrow enough can still be too tall.
        // "&&" means "and", and "<=" means "is smaller than or the same as".
        size.width <= available.width && size.height <= available.height
    }
}
