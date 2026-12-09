import Foundation
import Testing

@testable import EditModel

struct StraightenGeometryTests {
    private let size = CGSize(width: 6000, height: 4000)

    @Test func fittedFullFrameHasNoEmptyCornersAndKeepsAspect() {
        for degrees in [-45.0, -10, 0.5, 10, 30, 45] {
            let fitted = StraightenGeometry.fitted(.full, degrees: degrees, imageSize: size)
            #expect(StraightenGeometry.contains(fitted, degrees: degrees, imageSize: size), "\(degrees)°")
            let rect = fitted.pixelRect(in: size)
            #expect(abs(rect.width / rect.height - 1.5) < 1e-6, "\(degrees)°")
            #expect(abs(rect.midX - 3000) < 1e-6 && abs(rect.midY - 2000) < 1e-6)
        }
    }

    @Test func fittedFullFrameIsTheLargestPossible() {
        // Closed form for a centered box of the photo's own shape: s = min(w / (w·c + h·s), h / (w·s + h·c)).
        let radians = 10.0 * .pi / 180
        let (w, h) = (6000.0, 4000.0)
        let expected = min(w / (w * cos(radians) + h * sin(radians)), h / (w * sin(radians) + h * cos(radians)))
        let fitted = StraightenGeometry.fitted(.full, degrees: 10, imageSize: size)
        #expect(abs(fitted.width - expected) < 1e-6)
    }

    @Test func zeroDegreesAndSmallCropsStayUnchanged() {
        let crop = NormalizedRect(x: 0.4, y: 0.4, width: 0.2, height: 0.2)
        #expect(StraightenGeometry.fitted(.full, degrees: 0, imageSize: size) == .full)
        #expect(StraightenGeometry.fitted(crop, degrees: 10, imageSize: size) == crop)
    }

    @Test func cropWithCenterOffThePhotoIsRecentered() {
        let corner = NormalizedRect(x: 0, y: 0, width: 0.02, height: 0.02)
        let fitted = StraightenGeometry.fitted(corner, degrees: 40, imageSize: size)
        #expect(StraightenGeometry.contains(fitted, degrees: 40, imageSize: size))
    }

    @Test func limitedStopsAtTheEdgeOfTheTurnedPhoto() {
        let valid = StraightenGeometry.fitted(
            NormalizedRect(x: 0.3, y: 0.3, width: 0.3, height: 0.3), degrees: 15, imageSize: size)
        let candidate = NormalizedRect(x: 0.7, y: 0.3, width: 0.3, height: 0.3)  // far right: corner off the photo
        #expect(!StraightenGeometry.contains(candidate, degrees: 15, imageSize: size))
        let limited = StraightenGeometry.limited(from: valid, to: candidate, degrees: 15, imageSize: size)
        #expect(StraightenGeometry.contains(limited, degrees: 15, imageSize: size))
        #expect(limited.x > valid.x + 0.05)
        #expect(abs(limited.width - valid.width) < 1e-9)
    }

    @Test func straightenCountsAsEditAndMigrates() throws {
        var geometry = GeometryAdjustments()
        #expect(geometry.isNeutral)
        geometry.straighten = 2
        #expect(!geometry.isNeutral)

        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)
        var object = try #require(try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        var json = try #require(object["geometry"] as? [String: Any])
        json["straighten"] = nil
        object["geometry"] = json
        object["schemaVersion"] = 7
        let decoded = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded.geometry.straighten == 0)
        #expect(decoded.geometry.crop == recipe.geometry.crop)
    }
}
