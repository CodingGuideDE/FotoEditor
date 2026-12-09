import Foundation

/// The preset applied to a recipe, with its intensity and what the recipe looked like before,
/// so the intensity can be changed later (also after reopening the photo).
public struct LookReference: Codable, Sendable, Hashable {
    /// 0 = as before the preset, 100 = the preset, up to 150 extrapolates (PRODUCT_SPEC.md §8).
    public static let intensityRange: ClosedRange<Double> = 0...150
    public static let defaultIntensity: Double = 100

    public var presetID: String
    public var intensity: Double
    /// Values before the preset for the parameters it changes, keyed by `ParameterID.rawValue`
    /// (string keys keep the JSON an object).
    public var baseValues: [String: Double]
    /// Tone curves before the preset for the channels it replaces, keyed by `CurveChannel.rawValue`
    /// (schema 15; before, only the RGB curve as `baseToneCurve`).
    public var baseCurves: [String: [CurvePoint]]

    public init(
        presetID: String, intensity: Double, baseValues: [String: Double], baseCurves: [String: [CurvePoint]] = [:]
    ) {
        self.presetID = presetID
        self.intensity = intensity
        self.baseValues = baseValues
        self.baseCurves = baseCurves
    }
}
