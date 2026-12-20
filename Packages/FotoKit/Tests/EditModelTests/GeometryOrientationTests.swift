import Foundation
import Testing

@testable import EditModel

/// Turns, flips and perspective (schema v17): the model, the mapping and turning the view.
struct GeometryOrientationTests {
    private let size = CGSize(width: 300, height: 200)

    private func geometry(
        turns: Int = 0, flipH: Bool = false, flipV: Bool = false, vertical: Double = 0, horizontal: Double = 0,
        straighten: Double = 0, crop: NormalizedRect = .full
    ) -> GeometryAdjustments {
        var g = GeometryAdjustments()
        g.quarterTurns = turns
        g.flipHorizontal = flipH
        g.flipVertical = flipV
        g.perspectiveVertical = vertical
        g.perspectiveHorizontal = horizontal
        g.straighten = straighten
        g.crop = crop
        return g
    }

    private static let samples: [(Int, Bool, Bool, Double, Double, Double)] = [
        (0, false, false, 0, 0, 0), (1, false, false, 0, 0, 0), (2, true, false, 0, 0, 0),
        (3, false, true, 0, 0, 4), (0, false, false, 50, 0, 0), (1, true, false, -30, 60, -6),
    ]
    private let points = [NormalizedPoint(x: 0.2, y: 0.3), NormalizedPoint(x: 0.75, y: 0.6)]

    private func close(_ a: NormalizedPoint, _ b: NormalizedPoint, _ tolerance: Double = 1e-6) -> Bool {
        abs(a.x - b.x) < tolerance && abs(a.y - b.y) < tolerance
    }

    @Test func version16RecipeLoadsWithNeutralOrientation() throws {
        var recipe = EditRecipe()
        recipe.geometry.straighten = 3
        var object = try #require(try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        object["schemaVersion"] = 16
        var geometry = try #require(object["geometry"] as? [String: Any])
        for key in ["quarterTurns", "flipHorizontal", "flipVertical", "perspectiveVertical", "perspectiveHorizontal"] {
            geometry[key] = nil
        }
        object["geometry"] = geometry
        let decoded = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded.geometry.straighten == 3)
        #expect(decoded.geometry.quarterTurns == 0 && !decoded.geometry.flipHorizontal)
        #expect(decoded.geometry.perspectiveVertical == 0 && !decoded.geometry.changesFrame)
    }

    @Test func turnsAndFlipsAreEdits() {
        #expect(!geometry(turns: 1).isNeutral)
        #expect(!geometry(flipV: true).isNeutral)
        #expect(!geometry(horizontal: 10).isNeutral)
        #expect(geometry(turns: 4).isNeutral)
        #expect(geometry(turns: 1).frameSize(for: size) == CGSize(width: 200, height: 300))
    }

    @Test func mappingIsInvertible() {
        for s in Self.samples {
            let mapping = GeometryMapping(
                geometry: geometry(turns: s.0, flipH: s.1, flipV: s.2, vertical: s.3, horizontal: s.4, straighten: s.5),
                imageSize: size)
            for p in points {
                #expect(close(mapping.photoPoint(mapping.framePoint(p)), p))
            }
        }
    }

    @Test func quarterTurnMovesTheTopLeftCorner() {
        let corner = NormalizedPoint(x: 0, y: 0)
        #expect(
            close(GeometryMapping(geometry: geometry(turns: 1), imageSize: size).framePoint(corner), .init(x: 1, y: 0)))
        #expect(
            close(GeometryMapping(geometry: geometry(turns: 2), imageSize: size).framePoint(corner), .init(x: 1, y: 1)))
        #expect(
            close(GeometryMapping(geometry: geometry(turns: 3), imageSize: size).framePoint(corner), .init(x: 0, y: 1)))
        #expect(
            close(
                GeometryMapping(geometry: geometry(flipH: true), imageSize: size).framePoint(corner), .init(x: 1, y: 0))
        )
    }

    /// Turning the view turns everything on it: each point of the photo moves like the view.
    @Test func rotatingTurnsTheWholeView() {
        for s in Self.samples {
            let g = geometry(turns: s.0, flipH: s.1, flipV: s.2, vertical: s.3, horizontal: s.4, straighten: s.5)
            let before = GeometryMapping(geometry: g, imageSize: size)
            let right = GeometryMapping(geometry: g.rotated(clockwise: true), imageSize: size)
            let left = GeometryMapping(geometry: g.rotated(clockwise: false), imageSize: size)
            let flippedH = GeometryMapping(geometry: g.flippedHorizontally(), imageSize: size)
            let flippedV = GeometryMapping(geometry: g.flippedVertically(), imageSize: size)
            for p in points {
                let f = before.framePoint(p)
                #expect(close(right.framePoint(p), .init(x: 1 - f.y, y: f.x)), "cw \(s)")
                #expect(close(left.framePoint(p), .init(x: f.y, y: 1 - f.x)), "ccw \(s)")
                #expect(close(flippedH.framePoint(p), .init(x: 1 - f.x, y: f.y)), "flipH \(s)")
                #expect(close(flippedV.framePoint(p), .init(x: f.x, y: 1 - f.y)), "flipV \(s)")
            }
        }
    }

    @Test func cropTurnsWithTheView() {
        let g = geometry(crop: NormalizedRect(x: 0.1, y: 0.2, width: 0.5, height: 0.3))
        let right = g.rotated(clockwise: true)
        #expect(same(right.crop, NormalizedRect(x: 0.5, y: 0.1, width: 0.3, height: 0.5)))
        #expect(right.cropAspect.orientation != g.cropAspect.orientation)
        let back = g.rotated(clockwise: true).rotated(clockwise: false)
        #expect(same(back.crop, g.crop) && back.quarterTurns == 0)
        let twice = g.flippedHorizontally().flippedHorizontally()
        #expect(same(twice.crop, g.crop) && !twice.flipHorizontal)
        var four = g
        for _ in 0..<4 { four = four.rotated(clockwise: true) }
        #expect(same(four.crop, g.crop) && four.quarterTurns == 0 && four.cropAspect == g.cropAspect)
    }

    private func same(_ a: NormalizedRect, _ b: NormalizedRect) -> Bool {
        abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9 && abs(a.width - b.width) < 1e-9
            && abs(a.height - b.height) < 1e-9
    }

    @Test func bothFlipsAreAHalfTurn() {
        let g = GeometryAdjustments().flippedHorizontally().flippedVertically()
        #expect(!g.flipHorizontal && !g.flipVertical && g.quarterTurns == 2)
    }

    @Test func perspectiveOnlyWidensEdges() throws {
        let frame = CGSize(width: 100, height: 50)
        let corners = try #require(ParameterMapping.perspectiveCorners(geometry(vertical: 100), frameSize: frame))
        #expect(corners.bottomLeft == CGPoint(x: 0, y: 50) && corners.bottomRight == CGPoint(x: 100, y: 50))
        #expect(corners.topLeft.x < 0 && corners.topRight.x > 100)
        #expect(ParameterMapping.perspectiveCorners(GeometryAdjustments(), frameSize: frame) == nil)
    }
}
