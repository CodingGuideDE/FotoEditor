import Foundation
import Testing

@testable import EditModel

struct LocalColorRecipeTests {
    /// A v12 mask has no vibrance and tint color: they are added as neutral values.
    @Test func version12MaskGetsNeutralColorValues() throws {
        let json = """
            {
              "schemaVersion": 12,
              "masks": [{
                "id": "6C3F8C2E-6E7A-4C55-9C35-1D2A6F0B9A11", "name": "M", "isEnabled": true, "isInverted": false,
                "opacity": 100,
                "components": [{ "operation": "add", "kind": { "type": "subject", "subject": { "target": "subject", "points": [] } } }],
                "adjustments": { "exposure": 0.5, "contrast": 0, "highlights": 0, "shadows": 0, "whites": 0, "blacks": 0,
                                 "temperature": 10, "tint": 0, "saturation": -20 }
              }]
            }
            """
        let migrated = try RecipeCoder.migrateToV13(Data(json.utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["schemaVersion"] as? Int == 13)
        let mask = try #require((object["masks"] as? [[String: Any]])?.first)
        let adjustments = try #require(mask["adjustments"] as? [String: Any])
        #expect(adjustments["vibrance"] as? Int == 0)
        #expect(adjustments["colorHue"] as? Int == 0)
        #expect(adjustments["colorAmount"] as? Int == 0)
        #expect(adjustments["saturation"] as? Int == -20)
    }

    @Test func colorAdjustmentsRoundTripAndMapToTheRecipe() throws {
        var adjustments = LocalAdjustments()
        adjustments[.vibrance] = 30
        adjustments[.gradingGlobalHue] = 200
        adjustments[.gradingGlobalSaturation] = 45
        #expect(LocalAdjustments.supports(.vibrance))
        let recipe = adjustments.asRecipe
        #expect(recipe[.vibrance] == 30)
        #expect(recipe[.gradingGlobalHue] == 200)
        #expect(recipe[.gradingGlobalSaturation] == 45)
        let decoded = try JSONDecoder().decode(LocalAdjustments.self, from: JSONEncoder().encode(adjustments))
        #expect(decoded == adjustments)
    }

    @Test func valuesAreClampedToTheirRanges() {
        var adjustments = LocalAdjustments()
        adjustments[.gradingGlobalHue] = 500
        adjustments[.gradingGlobalSaturation] = -5
        #expect(adjustments.colorGrading.global.hue == 360)
        #expect(adjustments.colorGrading.global.saturation == 0)
    }
}
