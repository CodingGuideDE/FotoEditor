import Foundation

/// Encodes and decodes recipes, migrating older schema versions to the current one.
public enum RecipeCoder {
    public enum Error: Swift.Error, LocalizedError, Equatable {
        case unsupportedSchemaVersion(Int)

        public var errorDescription: String? {
            switch self {
            case .unsupportedSchemaVersion(let version):
                String(
                    localized: "This edit was created with a newer app version (schema \(version)).", bundle: .module)
            }
        }
    }

    private struct VersionProbe: Decodable {
        var schemaVersion: Int
    }

    public static func encode(_ recipe: EditRecipe) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(recipe)
    }

    public static func decode(_ data: Data) throws -> EditRecipe {
        let decoder = JSONDecoder()
        let version = try decoder.decode(VersionProbe.self, from: data).schemaVersion
        guard version <= EditRecipe.currentSchemaVersion else {
            throw Error.unsupportedSchemaVersion(version)
        }
        // Migrations, one step per version, applied in order. Each step only inserts what is
        // missing, so recipes written by any earlier version stay loadable.
        var data = data
        if version < 2 {
            data = try migrateV1toV2(data)
        } else {
            // Crop was developed in parallel to v3–v5, so builds without it wrote v3, v4 and v5
            // recipes that lack `geometry`. Insert it whenever it is missing.
            data = try insertMissingGeometry(data)
        }
        if version < 3 { data = try migrateToV3(data) }
        if version < 4 { data = try migrateToV4(data) }
        if version < 5 { data = try migrateToV5(data) }
        if version < 6 { data = try migrateToV6(data) }
        if version < 7 { data = try migrateToV7(data) }
        if version < 8 { data = try migrateToV8(data) }
        if version < 9 { data = try migrateToV9(data) }
        if version < 10 { data = try migrateToV10(data) }
        if version < 11 { data = try migrateToV11(data) }
        if version < 12 { data = try migrateToV12(data) }
        if version < 13 { data = try migrateToV13(data) }
        if version < 14 { data = try migrateToV14(data) }
        if version < 15 { data = try migrateToV15(data) }
        if version < 16 { data = try migrateToV16(data) }
        if version < 17 { data = try migrateToV17(data) }
        if version < 18 { data = try migrateToV18(data) }
        return try decoder.decode(EditRecipe.self, from: data)
    }

    /// v2 adds `geometry` (crop). v1 recipes had no crop, so the neutral geometry is inserted.
    static func migrateV1toV2(_ data: Data) throws -> Data {
        try insertMissingGeometry(data, schemaVersion: 2)
    }

    /// Inserts neutral `geometry` if the recipe has none; optionally sets `schemaVersion`.
    static func insertMissingGeometry(_ data: Data, schemaVersion: Int? = nil) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if object["geometry"] == nil {
            object["geometry"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(GeometryAdjustments()))
        }
        if let schemaVersion { object["schemaVersion"] = schemaVersion }
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v3 adds `hsl` and `colorGrading`. Missing groups are inserted as neutral values, so
    /// this step works on v1 and v2 recipes alike.
    static func migrateToV3(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        let encoder = JSONEncoder()
        if object["hsl"] == nil {
            object["hsl"] = try JSONSerialization.jsonObject(with: encoder.encode(HSLAdjustments()))
        }
        if object["colorGrading"] == nil {
            object["colorGrading"] = try JSONSerialization.jsonObject(with: encoder.encode(ColorGrading()))
        }
        object["schemaVersion"] = 3
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v4 adds `hsl.colorRanges` (pipette ranges); older recipes have none.
    static func migrateToV4(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var hsl = object["hsl"] as? [String: Any]
        else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe has no HSL object"))
        }
        if hsl["colorRanges"] == nil {
            hsl["colorRanges"] = [Any]()
        }
        object["hsl"] = hsl
        object["schemaVersion"] = 4
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v5 adds `masks`; older recipes have none. Other keys (e.g. `geometry` from v2) stay untouched.
    static func migrateToV5(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if object["masks"] == nil {
            object["masks"] = [Any]()
        }
        object["schemaVersion"] = 5
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v6 adds the lasso mask kind. Older recipes cannot contain one, so only the version
    /// changes. The bump keeps older app versions from opening recipes with a lasso mask they
    /// could not decode.
    static func migrateToV6(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        object["schemaVersion"] = 6
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v7 adds `curves`. Older recipes had no curves, so neutral ones are inserted.
    /// Only fills in what is missing, so it works on every earlier version.
    static func migrateToV7(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if object["curves"] == nil {
            object["curves"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(CurveAdjustments()))
        }
        object["schemaVersion"] = 7
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v8 adds `geometry.straighten`. Older recipes were never straightened, so 0 is inserted.
    static func migrateToV8(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var geometry = object["geometry"] as? [String: Any]
        else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe has no geometry object"))
        }
        if geometry["straighten"] == nil {
            geometry["straighten"] = 0.0
        }
        object["geometry"] = geometry
        object["schemaVersion"] = 8
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v9 adds `look` (applied preset). It is optional and older recipes have none, so only the
    /// version changes; unknown keys stay untouched.
    static func migrateToV9(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        object["schemaVersion"] = 9
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v10 adds `detail` (sharpening, noise reduction) and `effects` (vignette). Missing groups are
    /// inserted with their defaults; other keys stay untouched.
    static func migrateToV10(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        let encoder = JSONEncoder()
        if object["detail"] == nil {
            object["detail"] = try JSONSerialization.jsonObject(with: encoder.encode(DetailAdjustments()))
        }
        if object["effects"] == nil {
            object["effects"] = try JSONSerialization.jsonObject(with: encoder.encode(EffectsAdjustments()))
        }
        object["schemaVersion"] = 10
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v11 adds the mask component kind `subject` (subject, person, background via Vision).
    /// Older recipes cannot contain it, so only the version is raised. The bump keeps older app
    /// versions from opening recipes with a component kind they cannot decode.
    static func migrateToV11(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        object["schemaVersion"] = 11
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v12 adds the mask component kind `object` (any object picked by clicks). Older recipes
    /// cannot contain it, so only the version is raised.
    static func migrateToV12(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        object["schemaVersion"] = 12
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v13 adds `vibrance`, `colorHue` and `colorAmount` to every mask's adjustments. Older masks
    /// had none of them, so neutral values (0) are inserted where missing.
    static func migrateToV13(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if let masks = object["masks"] as? [[String: Any]] {
            object["masks"] = masks.map { mask in
                var mask = mask
                var adjustments = mask["adjustments"] as? [String: Any] ?? [:]
                for key in ["vibrance", "colorHue", "colorAmount"] where adjustments[key] == nil {
                    adjustments[key] = 0
                }
                mask["adjustments"] = adjustments
                return mask
            }
        }
        object["schemaVersion"] = 13
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v14 adds `feather` to object masks. Older object masks used Vision's edge as it is, so 0
    /// is inserted where missing; every other component stays untouched.
    static func migrateToV14(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if let masks = object["masks"] as? [[String: Any]] {
            object["masks"] = masks.map { mask in
                var mask = mask
                guard let components = mask["components"] as? [[String: Any]] else { return mask }
                // A component is `{ "operation": …, "kind": { "type": "object", "object": { … } } }`.
                mask["components"] = components.map { component in
                    guard var kind = component["kind"] as? [String: Any],
                        var objectMask = kind["object"] as? [String: Any], objectMask["feather"] == nil
                    else { return component }
                    objectMask["feather"] = ObjectMask.defaultFeather
                    kind["object"] = objectMask
                    var component = component
                    component["kind"] = kind
                    return component
                }
                return mask
            }
        }
        object["schemaVersion"] = 14
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v15 adds grain and fade to `effects` (neutral) and stores the base curves of an applied
    /// preset per channel: `look.baseToneCurve` becomes `look.baseCurves["rgb"]`.
    static func migrateToV15(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        let neutral = EffectsAdjustments()
        var effects = object["effects"] as? [String: Any] ?? [:]
        let defaults: [String: Double] = [
            "grainAmount": neutral.grainAmount, "grainSize": neutral.grainSize,
            "grainRoughness": neutral.grainRoughness, "fade": neutral.fade,
        ]
        for (key, value) in defaults where effects[key] == nil {
            effects[key] = value
        }
        object["effects"] = effects
        if var look = object["look"] as? [String: Any] {
            if look["baseCurves"] == nil {
                var curves: [String: Any] = [:]
                if let curve = look["baseToneCurve"] { curves[CurveChannel.rgb.rawValue] = curve }
                look["baseCurves"] = curves
            }
            look["baseToneCurve"] = nil
            object["look"] = look
        }
        object["schemaVersion"] = 15
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v16 stores a mask's adjustments in the recipe's groups (`light`, `color`, `hsl`,
    /// `colorGrading`, `curves`, `detail`, `effects`) instead of flat values. The flat values move
    /// into their groups; the tint color (`colorHue`, `colorAmount`) becomes the global color
    /// grading wheel, which rendered it before too. Groups older masks did not have are neutral.
    static func migrateToV16(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        if let masks = object["masks"] as? [[String: Any]] {
            object["masks"] = try masks.map { mask in
                var mask = mask
                let flat = mask["adjustments"] as? [String: Any] ?? [:]
                var adjustments = LocalAdjustments()
                func value(_ key: String) -> Double { (flat[key] as? NSNumber)?.doubleValue ?? 0 }
                adjustments.light.exposure = value("exposure")
                adjustments.light.contrast = value("contrast")
                adjustments.light.highlights = value("highlights")
                adjustments.light.shadows = value("shadows")
                adjustments.light.whites = value("whites")
                adjustments.light.blacks = value("blacks")
                adjustments.color.temperature = value("temperature")
                adjustments.color.tint = value("tint")
                adjustments.color.vibrance = value("vibrance")
                adjustments.color.saturation = value("saturation")
                adjustments.colorGrading.global.hue = value("colorHue")
                adjustments.colorGrading.global.saturation = value("colorAmount")
                mask["adjustments"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(adjustments))
                return mask
            }
        }
        object["schemaVersion"] = 16
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v17 adds quarter turns, flips and perspective to `geometry`. Older recipes had none, so
    /// the neutral values are inserted.
    static func migrateToV17(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var geometry = object["geometry"] as? [String: Any]
        else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe has no geometry object"))
        }
        let defaults: [String: Any] = [
            "quarterTurns": 0, "flipHorizontal": false, "flipVertical": false, "perspectiveVertical": 0.0,
            "perspectiveHorizontal": 0.0,
        ]
        for (key, value) in defaults where geometry[key] == nil {
            geometry[key] = value
        }
        object["geometry"] = geometry
        object["schemaVersion"] = 17
        return try JSONSerialization.data(withJSONObject: object)
    }

    /// v18 adds `variance` to every HSL band and picked color range: in the recipe's `hsl` and in
    /// each mask's `adjustments.hsl` (masks have their own HSL since v16). 0 = no change.
    static func migrateToV18(_ data: Data) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Recipe is not a JSON object"))
        }
        func withVariance(_ values: Any?) -> Any? {
            guard var values = values as? [String: Any] else { return values }
            if values["variance"] == nil { values["variance"] = 0.0 }
            return values
        }
        func migrated(_ hsl: Any?) -> Any? {
            guard var hsl = hsl as? [String: Any] else { return hsl }
            for band in HSLBand.allCases {
                hsl[band.rawValue] = withVariance(hsl[band.rawValue])
            }
            if let ranges = hsl["colorRanges"] as? [[String: Any]] {
                hsl["colorRanges"] = ranges.map { range in
                    var range = range
                    range["adjustments"] = withVariance(range["adjustments"])
                    return range
                }
            }
            return hsl
        }
        object["hsl"] = migrated(object["hsl"])
        if let masks = object["masks"] as? [[String: Any]] {
            object["masks"] = masks.map { mask in
                var mask = mask
                if var adjustments = mask["adjustments"] as? [String: Any] {
                    adjustments["hsl"] = migrated(adjustments["hsl"])
                    mask["adjustments"] = adjustments
                }
                return mask
            }
        }
        object["schemaVersion"] = 18
        return try JSONSerialization.data(withJSONObject: object)
    }
}
