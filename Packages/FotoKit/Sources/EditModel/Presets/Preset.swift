import Foundation

/// A look that sets some parameters of the recipe (PRODUCT_SPEC.md §8, ARCHITECTURE.md §3.3).
///
/// Parameters the preset doesn't list keep their value, so a preset never undoes the exposure or
/// crop a photo needed. Applying it with an intensity interpolates between the recipe before the
/// preset and the preset (`EditRecipe.applying(_:intensity:)`).
public struct Preset: Sendable, Identifiable, Hashable {
    /// Stable, persisted in `LookReference`. Never change it for a shipped preset.
    public let id: String
    public let title: String
    public let collection: PresetCollection
    /// Target values (UI values). At 100 % the parameter has exactly this value.
    public let values: [ParameterID: Double]
    /// Changes relative to the value before the preset, for parameters that depend on the photo
    /// (white balance): "warmer", not "this temperature".
    public let offsets: [ParameterID: Double]
    /// Tone curves the preset replaces (only `CurveChannel.toneChannels`: RGB, red, green, blue).
    /// Channels it doesn't list keep their curve. The red, green and blue curves give film looks
    /// their color shifts across the tonal range (e.g. cyan shadows, yellow highlights).
    public let curves: [CurveChannel: [CurvePoint]]

    /// `toneCurve` is the RGB curve; `channelCurves` may add red, green and blue.
    public init(
        id: String, title: String, collection: PresetCollection, values: [ParameterID: Double] = [:],
        offsets: [ParameterID: Double] = [:], toneCurve: [CurvePoint]? = nil,
        channelCurves: [CurveChannel: [CurvePoint]] = [:]
    ) {
        precondition(
            channelCurves.keys.allSatisfy(CurveChannel.toneChannels.contains), "Presets set tone curves only")
        self.id = id
        self.title = title
        self.collection = collection
        self.values = values
        self.offsets = offsets
        var curves = channelCurves
        if let toneCurve { curves[.rgb] = toneCurve }
        self.curves = curves
    }

    /// The RGB curve the preset sets, if any.
    public var toneCurve: [CurvePoint]? { curves[.rgb] }

    /// Every parameter the preset changes.
    public var parameters: Set<ParameterID> {
        Set(values.keys).union(offsets.keys)
    }
}

/// Groups of built-in presets, shown as chips in the presets panel.
public enum PresetCollection: String, CaseIterable, Sendable, Hashable, Identifiable {
    case natural
    case film
    /// Strong, film-like grades (teal & orange, bleach bypass …) for a distinct look.
    case cinema
    /// Stylised looks (cross process, pastel, moody …), like the signature presets of other apps.
    case creative
    case blackAndWhite
    case warm
    case cool
    /// The user's own presets (`UserPreset`), saved from their edits. Listed last.
    case user

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .natural: String(localized: "Natural", bundle: .module)
        case .film: String(localized: "Film", bundle: .module)
        case .cinema: String(localized: "Cinema", bundle: .module)
        case .creative: String(localized: "Creative", bundle: .module)
        case .blackAndWhite: String(localized: "Black & White", bundle: .module)
        case .warm: String(localized: "Warm", bundle: .module)
        case .cool: String(localized: "Cool", bundle: .module)
        case .user: String(localized: "My Presets", bundle: .module)
        }
    }
}
