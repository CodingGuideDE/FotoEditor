import Foundation

/// The color wheels of the Color Grading tool (PRODUCT_SPEC.md §5).
public enum ColorWheelID: String, CaseIterable, Codable, Sendable, Identifiable {
    case shadows
    case midtones
    case highlights
    case global

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .shadows: String(localized: "Shadows", bundle: .module)
        case .midtones: String(localized: "Midtones", bundle: .module)
        case .highlights: String(localized: "Highlights", bundle: .module)
        case .global: String(localized: "Global", bundle: .module)
        }
    }
}

/// One color wheel: hue 0…360° (0 = red, 120 = green, 240 = blue, like the wheel),
/// saturation 0…100 (distance from the center) and luminance −100…+100.
public struct ColorWheelValues: Codable, Sendable, Hashable {
    public var hue: Double = 0
    public var saturation: Double = 0
    public var luminance: Double = 0

    public init() {}

    /// The hue has no effect while saturation is 0, so it is not part of neutrality.
    public var isNeutral: Bool { saturation == 0 && luminance == 0 }
}

public struct ColorGrading: Codable, Sendable, Hashable {
    public static let neutralBlending = 50.0

    public var shadows = ColorWheelValues()
    public var midtones = ColorWheelValues()
    public var highlights = ColorWheelValues()
    public var global = ColorWheelValues()
    /// −100…+100: shifts the split between shadows and highlights (positive favours highlights).
    public var balance: Double = 0
    /// 0…100: how much the shadow, midtone and highlight ranges overlap.
    public var blending: Double = ColorGrading.neutralBlending

    public init() {}

    /// Balance and blending only shape the wheels' ranges; without a wheel they change nothing.
    public var hasVisibleEffect: Bool { ColorWheelID.allCases.contains { !self[$0].isNeutral } }

    /// Neutral means "nothing to reset": all values at their defaults.
    public var isNeutral: Bool {
        !hasVisibleEffect && balance == 0 && blending == Self.neutralBlending
            && ColorWheelID.allCases.allSatisfy { self[$0].hue == 0 }
    }

    public subscript(wheel: ColorWheelID) -> ColorWheelValues {
        get { self[keyPath: Self.keyPath(for: wheel)] }
        set { self[keyPath: Self.keyPath(for: wheel)] = newValue }
    }

    private static func keyPath(for wheel: ColorWheelID) -> WritableKeyPath<ColorGrading, ColorWheelValues> {
        switch wheel {
        case .shadows: \.shadows
        case .midtones: \.midtones
        case .highlights: \.highlights
        case .global: \.global
        }
    }
}
