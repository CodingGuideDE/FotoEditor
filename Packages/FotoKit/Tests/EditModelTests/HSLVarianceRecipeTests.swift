import Foundation
import Testing

@testable import EditModel

struct HSLVarianceRecipeTests {
    @Test func parametersAreHSLAndStored() {
        var recipe = EditRecipe()
        recipe[.hslRedVariance] = 40
        #expect(recipe.hsl.red.variance == 40)
        #expect(ParameterID.hslRedVariance.group == .hsl)
        #expect(ParameterID.hsl(.blue, .variance) == .hslBlueVariance)
        #expect(ParameterID.hslBlueVariance.wheelTarget == nil)
        recipe[.hslRedVariance] = 500
        #expect(recipe.hsl.red.variance == 100)  // clamped to the range
        #expect(!recipe.isNeutral(.hsl))
    }

    /// A v17 recipe has no `variance` anywhere: neither in the global HSL nor in masks or picked ranges.
    @Test func version17RecipeWithMaskAndRangeLoads() throws {
        var recipe = EditRecipe()
        recipe.hsl.red.hue = 10
        recipe.hsl.colorRanges = [HSLColorRange(lightness: 0.6, a: 0.1, b: 0.05)]
        var mask = LocalAdjustmentMask(
            name: "M", components: [MaskComponent(kind: .radialGradient(RadialGradientMask()))])
        mask.adjustments.hsl.blue.saturation = -20
        mask.adjustments.hsl.colorRanges = [HSLColorRange(lightness: 0.4, a: -0.05, b: 0.1)]
        recipe.masks = [mask]

        var json = try #require(try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        json["schemaVersion"] = 17
        func strip(_ hsl: Any?) -> Any? {
            guard var hsl = hsl as? [String: Any] else { return hsl }
            for band in HSLBand.allCases {
                if var values = hsl[band.rawValue] as? [String: Any] {
                    values["variance"] = nil
                    hsl[band.rawValue] = values
                }
            }
            hsl["colorRanges"] = (hsl["colorRanges"] as? [[String: Any]])?.map { range in
                var range = range
                if var adjustments = range["adjustments"] as? [String: Any] {
                    adjustments["variance"] = nil
                    range["adjustments"] = adjustments
                }
                return range
            }
            return hsl
        }
        json["hsl"] = strip(json["hsl"])
        json["masks"] = (json["masks"] as? [[String: Any]])?.map { mask in
            var mask = mask
            var adjustments = mask["adjustments"] as? [String: Any] ?? [:]
            adjustments["hsl"] = strip(adjustments["hsl"])
            mask["adjustments"] = adjustments
            return mask
        }
        let data = try JSONSerialization.data(withJSONObject: json)
        #expect(!String(decoding: data, as: UTF8.self).contains("variance"))

        let decoded = try RecipeCoder.decode(data)
        #expect(decoded.schemaVersion == 18)
        #expect(decoded == recipe)  // every variance came back as 0
    }
}
