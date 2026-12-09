import Foundation

/// The adjustments a mask applies to its area (PRODUCT_SPEC.md §7): the same groups, values and
/// ranges as the whole photo, except geometry. A mask is edited with the same tool panels as the
/// photo (EditorSession+MaskTarget); the render engine runs the same stages on the masked area.
// SPEC: "Tint color" (`colorGrading.global`) tints the masked area like the global color
// grading wheel; the user asked for changing colors inside masks (2026-11-25).
// SPEC: Every tool that edits the whole photo also edits a mask (user request 2026-12-08), so
// masks hold HSL, curves, color grading, detail and effects too (schema 16).
public struct LocalAdjustments: Codable, Sendable, Hashable {
    /// The groups a mask can change. Geometry (crop, straighten) belongs to the photo only.
    public static let groups: [AdjustmentGroup] = [
        .light, .color, .hsl, .colorGrading, .curves, .detail, .effects,
    ]

    /// The quick sliders of the mask panel, in display order. Every other parameter of `groups`
    /// is edited in its own tool panel while the mask is selected.
    public static let parameters: [ParameterID] = [
        .exposure, .contrast, .highlights, .shadows, .whites, .blacks, .temperature, .tint, .vibrance, .saturation,
        .gradingGlobalHue, .gradingGlobalSaturation,
    ]

    /// The parameters of the "tint color" section: hue and strength of a color laid over the area
    /// (the global color grading wheel).
    public static let tintParameters: [ParameterID] = [.gradingGlobalHue, .gradingGlobalSaturation]

    public var light = LightAdjustments()
    public var color = ColorAdjustments()
    public var hsl = HSLAdjustments()
    public var colorGrading = ColorGrading()
    public var curves = CurveAdjustments()
    public var detail = DetailAdjustments()
    public var effects = EffectsAdjustments()

    public init() {}

    /// Takes the groups a mask can hold from `recipe`; everything else is ignored.
    public init(_ recipe: EditRecipe) {
        light = recipe.light
        color = recipe.color
        hsl = recipe.hsl
        colorGrading = recipe.colorGrading
        curves = recipe.curves
        detail = recipe.detail
        effects = recipe.effects
    }

    public var isNeutral: Bool { self == LocalAdjustments() }

    public static func supports(_ group: AdjustmentGroup) -> Bool {
        groups.contains(group)
    }

    public static func supports(_ parameter: ParameterID) -> Bool {
        supports(parameter.group)
    }

    /// Setting clamps to the parameter's range. Only parameters of `groups` are supported.
    public subscript(parameter: ParameterID) -> Double {
        get {
            precondition(Self.supports(parameter), "\(parameter) is not a local adjustment")
            return asRecipe[parameter]
        }
        set {
            precondition(Self.supports(parameter), "\(parameter) is not a local adjustment")
            var recipe = asRecipe
            recipe[parameter] = newValue
            self = LocalAdjustments(recipe)
        }
    }

    /// The same adjustments as a global recipe, so the render stages and tool panels can be
    /// reused for the masked area without a second implementation.
    public var asRecipe: EditRecipe {
        var recipe = EditRecipe()
        recipe.light = light
        recipe.color = color
        recipe.hsl = hsl
        recipe.colorGrading = colorGrading
        recipe.curves = curves
        recipe.detail = detail
        recipe.effects = effects
        return recipe
    }
}
