import Foundation

/// One control point of a curve. Both coordinates are normalized to 0…1.
public struct CurvePoint: Codable, Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The curves that can be edited in the Curves tool.
///
/// Tone curves map input to output brightness (identity = diagonal). The other curves map a
/// property of a color (x) to a change of another property (y): y = 0.5 means "no change",
/// so their neutral state is a flat line in the middle.
///
/// SPEC: PRODUCT_SPEC §6 lists RGB, R, G, B. The hue curves were added on request (2026-11-16).
public enum CurveChannel: String, CaseIterable, Codable, Sendable, Hashable {
    case rgb
    case red
    case green
    case blue
    case hueVsHue
    case hueVsSaturation
    case hueVsLuminance
    case luminanceVsSaturation

    public static let toneChannels: [CurveChannel] = [.rgb, .red, .green, .blue]
    public static let colorChannels: [CurveChannel] = [
        .hueVsHue, .hueVsSaturation, .hueVsLuminance, .luminanceVsSaturation,
    ]

    /// `true` for the brightness curves (RGB, R, G, B).
    public var isTone: Bool { Self.toneChannels.contains(self) }

    /// `true` when x is a hue angle, so the curve wraps around from 1 back to 0.
    public var isPeriodic: Bool {
        switch self {
        case .hueVsHue, .hueVsSaturation, .hueVsLuminance: true
        default: false
        }
    }

    /// Output value that leaves the image unchanged, for flat (non-tone) curves.
    public static let neutralLevel = 0.5

    /// The curve's neutral points: the diagonal for tone curves, no points (a flat line at
    /// `neutralLevel`) for the others.
    public var neutralPoints: [CurvePoint] {
        isTone ? [CurvePoint(x: 0, y: 0), CurvePoint(x: 1, y: 1)] : []
    }
}

/// Curves of an edit (pipeline stage 7, ARCHITECTURE.md §4.1). Added in schema 7.
public struct CurveAdjustments: Codable, Sendable, Hashable {
    /// PRODUCT_SPEC §6: up to 16 points per channel.
    public static let maximumPoints = 16

    public var rgb = CurveChannel.rgb.neutralPoints
    public var red = CurveChannel.red.neutralPoints
    public var green = CurveChannel.green.neutralPoints
    public var blue = CurveChannel.blue.neutralPoints
    public var hueVsHue = CurveChannel.hueVsHue.neutralPoints
    public var hueVsSaturation = CurveChannel.hueVsSaturation.neutralPoints
    public var hueVsLuminance = CurveChannel.hueVsLuminance.neutralPoints
    public var luminanceVsSaturation = CurveChannel.luminanceVsSaturation.neutralPoints

    public init() {}

    public subscript(channel: CurveChannel) -> [CurvePoint] {
        get {
            switch channel {
            case .rgb: rgb
            case .red: red
            case .green: green
            case .blue: blue
            case .hueVsHue: hueVsHue
            case .hueVsSaturation: hueVsSaturation
            case .hueVsLuminance: hueVsLuminance
            case .luminanceVsSaturation: luminanceVsSaturation
            }
        }
        set {
            switch channel {
            case .rgb: rgb = newValue
            case .red: red = newValue
            case .green: green = newValue
            case .blue: blue = newValue
            case .hueVsHue: hueVsHue = newValue
            case .hueVsSaturation: hueVsSaturation = newValue
            case .hueVsLuminance: hueVsLuminance = newValue
            case .luminanceVsSaturation: luminanceVsSaturation = newValue
            }
        }
    }

    /// A curve is neutral when all its points lie on the neutral line, however many there are.
    /// Tone curves also need their end points at 0 and 1: beyond them the curve stays flat,
    /// so moved end points clip shadows or highlights.
    public func isNeutral(_ channel: CurveChannel) -> Bool {
        let points = self[channel]
        if channel.isTone, !points.isEmpty {
            guard let first = points.first, let last = points.last, first.x <= 1e-9, last.x >= 1 - 1e-9
            else { return false }
        }
        return points.allSatisfy { point in
            abs(point.y - (channel.isTone ? point.x : CurveChannel.neutralLevel)) < 1e-9
        }
    }

    public var isNeutral: Bool {
        CurveChannel.allCases.allSatisfy(isNeutral)
    }
}
