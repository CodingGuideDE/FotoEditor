import Foundation

/// The eight color ranges of the HSL tool (PRODUCT_SPEC.md §5), in hue order.
public enum HSLBand: String, CaseIterable, Codable, Sendable, Identifiable {
    case red
    case orange
    case yellow
    case green
    case aqua
    case blue
    case purple
    case magenta

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .red: String(localized: "Red", bundle: .module)
        case .orange: String(localized: "Orange", bundle: .module)
        case .yellow: String(localized: "Yellow", bundle: .module)
        case .green: String(localized: "Green", bundle: .module)
        case .aqua: String(localized: "Aqua", bundle: .module)
        case .blue: String(localized: "Blue", bundle: .module)
        case .purple: String(localized: "Purple", bundle: .module)
        case .magenta: String(localized: "Magenta", bundle: .module)
        }
    }
}

/// Hue, saturation and luminance shift of one band, each −100…+100, and its variance.
public struct HSLBandValues: Codable, Sendable, Hashable {
    public var hue: Double = 0
    public var saturation: Double = 0
    public var luminance: Double = 0
    /// Color contrast within the band, −100…+100 (schema v18): > 0 makes neighbouring pixels of
    /// this color differ more in hue, saturation and lightness, < 0 makes the color more uniform.
    public var variance: Double = 0

    public init() {}

    public var isNeutral: Bool { self == HSLBandValues() }
}

public struct HSLAdjustments: Codable, Sendable, Hashable {
    public var red = HSLBandValues()
    public var orange = HSLBandValues()
    public var yellow = HSLBandValues()
    public var green = HSLBandValues()
    public var aqua = HSLBandValues()
    public var blue = HSLBandValues()
    public var purple = HSLBandValues()
    public var magenta = HSLBandValues()
    /// Color ranges picked from the photo with the pipette (at most `maximumColorRanges`),
    /// applied in addition to the bands. Added in schema v4.
    public var colorRanges: [HSLColorRange] = []

    /// Upper limit for picked color ranges; the kernel has one slot per range.
    public static let maximumColorRanges = 4

    public init() {}

    public var isNeutral: Bool { self == HSLAdjustments() }

    public subscript(band: HSLBand) -> HSLBandValues {
        get { self[keyPath: Self.keyPath(for: band)] }
        set { self[keyPath: Self.keyPath(for: band)] = newValue }
    }

    private static func keyPath(for band: HSLBand) -> WritableKeyPath<HSLAdjustments, HSLBandValues> {
        switch band {
        case .red: \.red
        case .orange: \.orange
        case .yellow: \.yellow
        case .green: \.green
        case .aqua: \.aqua
        case .blue: \.blue
        case .purple: \.purple
        case .magenta: \.magenta
        }
    }
}

/// A color range picked from the photo with the HSL pipette: a soft region in OKLCh around the
/// picked color (hue, chroma and lightness), with its own hue, saturation and luminance shift.
public struct HSLColorRange: Codable, Sendable, Hashable, Identifiable {
    /// UI bounds and default of `range`.
    public static let rangeBounds: ClosedRange<Double> = 0...100
    public static let defaultRange = 50.0

    public var id: UUID
    /// The picked color in OKLab, as it enters the HSL stage.
    public var lightness: Double
    public var a: Double
    public var b: Double
    /// Size of the selected region around the color, 0 (narrow) … 100 (wide).
    public var range: Double = HSLColorRange.defaultRange
    /// Hue, saturation and luminance shift for the region, each −100…+100.
    public var adjustments = HSLBandValues()

    public init(id: UUID = UUID(), lightness: Double, a: Double, b: Double) {
        self.id = id
        self.lightness = lightness
        self.a = a
        self.b = b
    }

    /// OKLab chroma of the picked color.
    public var chroma: Double { (a * a + b * b).squareRoot() }
}
