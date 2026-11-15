import Foundation
import Testing

@testable import EditModel

struct EditRecipeTests {
    @Test func defaultRecipeIsNeutral() {
        let recipe = EditRecipe()
        #expect(recipe.isNeutral)
        for group in AdjustmentGroup.allCases {
            #expect(recipe.isNeutral(group))
        }
    }

    @Test(arguments: ParameterID.allCases)
    func subscriptRoundTrip(parameter: ParameterID) {
        var recipe = EditRecipe()
        let descriptor = ParameterDescriptor.descriptor(for: parameter)
        let value = descriptor.range.lowerBound + (descriptor.range.upperBound - descriptor.range.lowerBound) * 0.75
        recipe[parameter] = value
        #expect(recipe[parameter] == value)
        #expect(!recipe.isNeutral(parameter.group))
        #expect(!recipe.isNeutral)
    }

    @Test(arguments: ParameterID.allCases)
    func subscriptClampsToRange(parameter: ParameterID) {
        var recipe = EditRecipe()
        let range = ParameterDescriptor.descriptor(for: parameter).range
        recipe[parameter] = range.upperBound + 1000
        #expect(recipe[parameter] == range.upperBound)
        recipe[parameter] = range.lowerBound - 1000
        #expect(recipe[parameter] == range.lowerBound)
    }

    @Test func resetGroupOnlyAffectsThatGroup() {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        recipe[.saturation] = 20
        recipe.reset(.light)
        #expect(recipe.isNeutral(.light))
        #expect(recipe[.saturation] == 20)
    }

    @Test func everyParameterHasDistinctStorage() {
        // Guards against two ParameterIDs accidentally sharing one key path.
        var recipe = EditRecipe()
        for (index, parameter) in ParameterID.allCases.enumerated() {
            recipe[parameter] = Double(index + 1) / 100
        }
        for (index, parameter) in ParameterID.allCases.enumerated() {
            #expect(recipe[parameter] == Double(index + 1) / 100)
        }
    }

    @Test func neutralValueIsInsideRange() {
        for parameter in ParameterID.allCases {
            let descriptor = ParameterDescriptor.descriptor(for: parameter)
            #expect(descriptor.range.contains(descriptor.neutral))
            #expect(EditRecipe()[parameter] == descriptor.neutral)
        }
    }
}

struct RecipeCoderTests {
    @Test func roundTrip() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.35
        recipe[.tint] = -12
        let decoded = try RecipeCoder.decode(try RecipeCoder.encode(recipe))
        #expect(decoded == recipe)
    }

    @Test func decodesSchemaVersion1Fixture() throws {
        let json = """
            {
              "schemaVersion": 1,
              "light": { "exposure": 1.5, "contrast": 10, "highlights": -20, "shadows": 30, "whites": 0, "blacks": -5 },
              "color": { "temperature": 15, "tint": 0, "vibrance": 25, "saturation": -10 }
            }
            """
        let recipe = try RecipeCoder.decode(Data(json.utf8))
        #expect(recipe[.exposure] == 1.5)
        #expect(recipe[.shadows] == 30)
        #expect(recipe[.vibrance] == 25)
    }

    @Test func rejectsFutureSchemaVersion() {
        let json = #"{ "schemaVersion": 999 }"#
        #expect(throws: RecipeCoder.Error.unsupportedSchemaVersion(999)) {
            try RecipeCoder.decode(Data(json.utf8))
        }
    }
}
