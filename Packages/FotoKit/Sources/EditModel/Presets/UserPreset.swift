import Foundation

/// A preset the user saved from an edit (PRODUCT_SPEC.md §8 "Eigene Presets"). Stored as a
/// `.fotopreset` JSON file; `preset` turns it into a `Preset` that applies, blends and is
/// recognized like the built-in ones.
public struct UserPreset: Codable, Sendable, Hashable, Identifiable {
    public static let fileExtension = "fotopreset"
    /// Version of the file format. Raise it (with a migration) when the stored fields change.
    public static let currentFormatVersion = 1
    /// Prefix of `Preset.id`, so a user preset never collides with a built-in one.
    public static let idPrefix = "user."

    /// Groups a user preset can contain. Geometry and masks belong to one photo (§8).
    public static let selectableGroups: [AdjustmentGroup] = [
        .light, .color, .hsl, .colorGrading, .curves, .detail, .effects,
    ]
    /// Preselected when saving.
    // SPEC: §8 names light, color, HSL, curves and effects; color grading is a look as well and
    // is preselected too. Detail (sharpening, noise) depends on the photo and is off by default.
    public static let defaultGroups: Set<AdjustmentGroup> = [.light, .color, .hsl, .colorGrading, .curves, .effects]

    public var formatVersion: Int
    public var id: UUID
    public var title: String
    public var created: Date
    /// The groups chosen when saving.
    public var groups: [AdjustmentGroup]
    /// UI values by `ParameterID.rawValue`.
    public var values: [String: Double]
    /// Tone curves by `CurveChannel.rawValue` (only `CurveChannel.toneChannels`).
    public var curves: [String: [CurvePoint]]

    /// Every parameter of `groups` with its value in `recipe`, including neutral ones: applying
    /// the preset gives the same look on any photo, whatever that photo had before.
    // SPEC: Picked HSL color ranges and the color curves (hue/saturation/luminance) belong to one
    // photo's colors and are not saved; HSL saves the 8 bands. White balance is saved as the
    // slider value, which is relative to the photo's own white balance.
    public init(
        title: String, recipe: EditRecipe, groups: Set<AdjustmentGroup>, id: UUID = UUID(), created: Date = Date()
    ) {
        formatVersion = Self.currentFormatVersion
        self.id = id
        self.title = title
        self.created = created
        let chosen = Self.selectableGroups.filter(groups.contains)
        self.groups = chosen
        var values: [String: Double] = [:]
        for parameter in ParameterID.allCases where chosen.contains(parameter.group) {
            values[parameter.rawValue] = recipe[parameter]
        }
        self.values = values
        var curves: [String: [CurvePoint]] = [:]
        if chosen.contains(.curves) {
            for channel in CurveChannel.toneChannels {
                curves[channel.rawValue] = recipe.curves[channel]
            }
        }
        self.curves = curves
    }

    /// The preset that applies these values (collection `.user`).
    public var preset: Preset {
        var parameterValues: [ParameterID: Double] = [:]
        for (raw, value) in values {
            if let parameter = ParameterID(rawValue: raw) { parameterValues[parameter] = value }
        }
        var channelCurves: [CurveChannel: [CurvePoint]] = [:]
        for (raw, curve) in curves {
            if let channel = CurveChannel(rawValue: raw), CurveChannel.toneChannels.contains(channel) {
                channelCurves[channel] = curve
            }
        }
        return Preset(
            id: Self.idPrefix + id.uuidString, title: title, collection: .user, values: parameterValues,
            channelCurves: channelCurves)
    }

    // MARK: File

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public enum Error: Swift.Error {
        case unsupportedFormatVersion(Int)
    }

    /// Reads a `.fotopreset` file. Unknown parameters (from a newer app) are ignored when applying.
    public static func decoded(from data: Data) throws -> UserPreset {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let preset = try decoder.decode(UserPreset.self, from: data)
        guard preset.formatVersion <= currentFormatVersion else {
            throw Error.unsupportedFormatVersion(preset.formatVersion)
        }
        return preset
    }
}
