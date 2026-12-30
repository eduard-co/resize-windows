import CoreGraphics

public enum AspectRatio: String, CaseIterable, Identifiable, Sendable {
    case fourThree = "4:3"
    case sixteenNine = "16:9"
    case sixteenTen = "16:10"

    public var id: String { rawValue }

    public var value: Double {
        switch self {
        case .fourThree: return 4.0 / 3.0
        case .sixteenNine: return 16.0 / 9.0
        case .sixteenTen: return 16.0 / 10.0
        }
    }

    /// The presets offered for this ratio, smallest first.
    public var resolutions: [Resolution] {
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

/// A window size in points, the unit macOS uses for windows.
public struct Resolution: Hashable, Identifiable, Sendable {
    public let width: Int
    public let height: Int

    public init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
    }

    public init(_ size: CGSize) {
        self.init(Int(size.width.rounded()), Int(size.height.rounded()))
    }

    public var id: String { label }
    public var label: String { "\(width) × \(height)" }
    public var size: CGSize { CGSize(width: width, height: height) }

    public func fits(in available: CGSize) -> Bool {
        size.width <= available.width && size.height <= available.height
    }
}
