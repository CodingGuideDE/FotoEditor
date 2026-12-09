import Foundation
import Testing

@testable import EditModel

struct CurveModelTests {
    private func points(_ pairs: [(Double, Double)]) -> [CurvePoint] {
        pairs.map { CurvePoint(x: $0.0, y: $0.1) }
    }

    // MARK: Neutral state

    @Test func newCurvesAreNeutral() {
        let curves = CurveAdjustments()
        #expect(curves.isNeutral)
        #expect(EditRecipe().isNeutral(.curves))
        for channel in CurveChannel.allCases {
            let spline = CurveSpline(curves[channel], channel: channel)
            for x in stride(from: 0.0, through: 1.0, by: 0.1) {
                let expected = channel.isTone ? x : CurveChannel.neutralLevel
                #expect(abs(spline.value(at: x) - expected) < 1e-12, "\(channel) at \(x)")
            }
        }
    }

    @Test func pointsOnTheNeutralLineStayNeutral() {
        var curves = CurveAdjustments()
        curves.rgb = points([(0, 0), (0.3, 0.3), (1, 1)])
        curves.hueVsSaturation = points([(0.2, 0.5), (0.4, 0.5)])
        #expect(curves.isNeutral)
    }

    @Test func movedToneEndPointIsNotNeutral() {
        var curves = CurveAdjustments()
        // On the diagonal, but everything below 0.1 is clipped to 0.1.
        curves.red = points([(0.1, 0.1), (1, 1)])
        #expect(!curves.isNeutral(.red))
        #expect(CurveSpline(curves.red, channel: .red).value(at: 0) == 0.1)
    }

    // MARK: Interpolation

    @Test func splinePassesThroughPointsWithoutOvershoot() {
        let pts = points([(0, 0), (0.25, 0.4), (0.5, 0.45), (0.75, 0.9), (1, 1)])
        let spline = CurveSpline(pts, channel: .rgb)
        for point in pts {
            #expect(abs(spline.value(at: point.x) - point.y) < 1e-12)
        }
        // Rising points → rising curve, never outside the neighboring values.
        let samples = spline.samples(count: 400)
        #expect(zip(samples, samples.dropFirst()).allSatisfy { $0 <= $1 + 1e-12 })
        #expect(samples.allSatisfy { (0...1).contains($0) })
    }

    @Test func flatStretchBetweenEqualPointsStaysFlat() {
        let spline = CurveSpline(points([(0.2, 0.5), (0.3, 0.9), (0.4, 0.5), (0.6, 0.5)]), channel: .hueVsSaturation)
        for x in stride(from: 0.4, through: 0.6, by: 0.02) {
            #expect(abs(spline.value(at: x) - 0.5) < 1e-12)
        }
    }

    @Test func hueCurvesWrapAround() {
        let spline = CurveSpline(points([(0.05, 0.8), (0.5, 0.5), (0.95, 0.6)]), channel: .hueVsHue)
        #expect(abs(spline.value(at: 0) - spline.value(at: 1)) < 1e-12)
        // Between the last and the first point (across 0) the curve is smooth and in range.
        let a = spline.value(at: 0.98)
        let b = spline.value(at: 0.02)
        #expect((0.6...0.8).contains(a) && (0.6...0.8).contains(b))
    }

    @Test func singlePointMovesTheWholeCurve() {
        let spline = CurveSpline(points([(0.4, 0.7)]), channel: .luminanceVsSaturation)
        #expect(spline.value(at: 0) == 0.7 && spline.value(at: 1) == 0.7)
    }

    // MARK: Editing

    @Test func insertingOnToneCurveKeepsCurveShape() throws {
        let start = CurveChannel.rgb.neutralPoints
        let (pts, index) = try #require(CurveEditing.insert(at: 0.4, into: start, channel: .rgb))
        #expect(pts.count == 3 && index == 1)
        #expect(abs(pts[1].y - 0.4) < 1e-12)  // on the diagonal: nothing changes yet
    }

    @Test func firstPointOnFlatCurveGetsNeutralAnchors() throws {
        let (pts, index) = try #require(CurveEditing.insert(at: 0.95, into: [], channel: .hueVsLuminance))
        #expect(pts.count == 3)
        #expect(pts[index].x == 0.95)
        // The right anchor wraps around to 0.05.
        #expect(pts.map(\.x).contains { abs($0 - 0.05) < 1e-12 })
        #expect(pts.allSatisfy { $0.y == CurveChannel.neutralLevel })

        // Luminance vs Saturation doesn't wrap: the anchor past 1 is dropped.
        let lum = try #require(CurveEditing.insert(at: 0.95, into: [], channel: .luminanceVsSaturation))
        #expect(lum.points.count == 2)
    }

    @Test func insertRespectsGapAndLimit() {
        let pts = points([(0, 0), (0.5, 0.5), (1, 1)])
        #expect(CurveEditing.insert(at: 0.505, into: pts, channel: .rgb) == nil)
        let full = (0..<CurveAdjustments.maximumPoints).map { CurvePoint(x: Double($0) / 15, y: 0) }
        #expect(CurveEditing.insert(at: 0.51, into: full, channel: .rgb) == nil)
    }

    @Test func movingStopsAtNeighborsAndRange() {
        let pts = points([(0, 0), (0.3, 0.3), (0.6, 0.6), (1, 1)])
        let moved = CurveEditing.move(1, to: CurvePoint(x: 0.9, y: 1.4), in: pts, channel: .rgb)
        #expect(abs(moved[1].x - (0.6 - CurveEditing.minimumGap)) < 1e-12)
        #expect(moved[1].y == 1)
        let first = CurveEditing.move(0, to: CurvePoint(x: -0.3, y: 0.2), in: pts, channel: .rgb)
        #expect(first[0] == CurvePoint(x: 0, y: 0.2))
    }

    @Test func toneEndPointsCannotBeRemoved() {
        let pts = points([(0, 0), (0.5, 0.6), (1, 1)])
        #expect(!CurveEditing.canRemove(0, from: pts, channel: .rgb))
        #expect(!CurveEditing.canRemove(2, from: pts, channel: .rgb))
        #expect(CurveEditing.remove(1, from: pts, channel: .rgb).count == 2)
        #expect(CurveEditing.remove(0, from: pts, channel: .hueVsHue).count == 2)
    }

    // MARK: Mapping

    @Test func mappingCombinesRGBAndChannelCurves() {
        var curves = CurveAdjustments()
        #expect(ParameterMapping.curves(curves).isNeutral)

        curves.rgb = points([(0, 0.2), (1, 1)])  // lift blacks
        curves.red = points([(0, 0), (1, 0.5)])  // halve red
        let mapped = ParameterMapping.curves(curves)
        #expect(mapped.hasTone && !mapped.hasColor)
        #expect(abs(mapped.red[0] - 0.1) < 1e-9)  // red(rgb(0)) = red(0.2) = 0.1
        #expect(abs(mapped.green[0] - 0.2) < 1e-9)
        #expect(mapped.red.count == ParameterMapping.Curves.sampleCount)
    }

    @Test func mappingScalesColorCurves() {
        var curves = CurveAdjustments()
        curves.hueVsHue = points([(0.5, 1)])
        curves.hueVsSaturation = points([(0.5, 0)])
        let mapped = ParameterMapping.curves(curves)
        #expect(abs(mapped.hueShift[0] - ParameterMapping.Curves.maximumHueShift) < 1e-12)
        #expect(mapped.hueSaturation[0] == 0)
        #expect(mapped.hueLuminance.isEmpty && mapped.luminanceSaturation.isEmpty)
    }

    // MARK: Persistence

    @Test func curvesRoundTrip() throws {
        var recipe = EditRecipe()
        recipe.curves.rgb = points([(0, 0), (0.25, 0.2), (0.75, 0.85), (1, 1)])
        recipe.curves.hueVsSaturation = points([(0.1, 0.5), (0.2, 0.9), (0.3, 0.5)])
        let decoded = try RecipeCoder.decode(try RecipeCoder.encode(recipe))
        #expect(decoded == recipe)
        #expect(!decoded.isNeutral(.curves))
    }

    @Test func olderRecipesGetNeutralCurves() throws {
        // A v4/v5 recipe: everything of today except `curves`.
        var current = EditRecipe()
        current[.exposure] = 0.5
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(current)) as? [String: Any])
        object["curves"] = nil
        object["schemaVersion"] = 4
        let recipe = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(recipe.curves == CurveAdjustments())
        #expect(recipe[.exposure] == 0.5)
    }
}
