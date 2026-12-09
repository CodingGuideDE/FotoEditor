import CoreGraphics
import CoreImage
import EditModel
import Foundation
import Testing
import UniformTypeIdentifiers

@testable import MediaIO
@testable import RenderEngine

/// HSL pipette: color ranges picked from the photo.
struct HSLColorRangeRenderTests {
    private static let skin = SIMD3<Double>(0.7, 0.42, 0.3)
    private static let blueSky = SIMD3<Double>(0.1, 0.3, 0.8)
    private static let green = SIMD3<Double>(0.1, 0.5, 0.08)

    /// A recipe with one range picked at `color`.
    private static func recipe(
        pickedAt color: SIMD3<Double>, range: Double = HSLColorRange.defaultRange,
        _ change: (inout HSLBandValues) -> Void
    ) -> EditRecipe {
        let lab = Patch.lab(color)
        var picked = HSLColorRange(lightness: lab.l, a: lab.a, b: lab.b)
        picked.range = range
        change(&picked.adjustments)
        var recipe = EditRecipe()
        recipe.hsl.colorRanges = [picked]
        return recipe
    }

    @Test func pickedColorGetsTheFullEffect() throws {
        let recipe = Self.recipe(pickedAt: Self.skin) { $0.saturation = -100 }
        #expect(Patch.chroma(try Patch.render(recipe, Self.skin)) < 0.005)
    }

    @Test func distantColorsStayUnchanged() throws {
        let recipe = Self.recipe(pickedAt: Self.skin) {
            $0.saturation = -100
            $0.luminance = 100
        }
        for color in [Self.blueSky, Self.green, SIMD3(0.18, 0.18, 0.18)] {
            #expect(Patch.distance(try Patch.render(recipe, color), color) < 0.002, "\(color)")
        }
    }

    @Test func effectFadesWithDistance() throws {
        // Same hue as the pick, increasingly different lightness: the weight falls off smoothly.
        // The luminance change is the bow 0.6·weight·L(1−L), so divide by L(1−L) to get the weight.
        let recipe = Self.recipe(pickedAt: Self.skin) { $0.luminance = -100 }
        let picked = Patch.lab(Self.skin)
        var previous = Double.infinity
        for offset in stride(from: 0.0, through: 0.35, by: 0.025) {
            let l = picked.l - offset
            let color = Patch.linear(fromOKLab: l, picked.a, picked.b)
            let weight = abs(Patch.lightness(try Patch.render(recipe, color)) - l) / (0.6 * l * (1 - l))
            #expect(weight <= previous + 0.01, "offset \(offset)")
            #expect(previous == .infinity || previous - weight < 0.25, "no jump at offset \(offset)")
            previous = weight
        }
        #expect(previous < 0.01, "outside the range nothing changes")
    }

    @Test func rangeSliderWidensTheSelection() throws {
        // A colour 35° of hue away from the pick: outside a narrow range, inside a wide one.
        let picked = Patch.lab(Self.skin)
        let chroma = (picked.a * picked.a + picked.b * picked.b).squareRoot()
        let angle = atan2(picked.b, picked.a) + 35 * .pi / 180
        let neighbour = Patch.linear(fromOKLab: picked.l, chroma * cos(angle), chroma * sin(angle))
        func effect(range: Double) throws -> Double {
            let recipe = Self.recipe(pickedAt: Self.skin, range: range) { $0.saturation = -100 }
            return Patch.chroma(neighbour) - Patch.chroma(try Patch.render(recipe, neighbour))
        }
        #expect(try effect(range: 0) < 0.02 * chroma)
        #expect(try effect(range: 100) > 0.5 * chroma)
    }

    @Test func hueWrapsAroundZero() throws {
        // Pick a magenta-red just below 360° OKLab hue; a red just above 0° is its neighbour.
        let below = Patch.linear(fromOKLab: 0.6, 0.15 * cos(-0.05), 0.15 * sin(-0.05))
        let above = Patch.linear(fromOKLab: 0.6, 0.15 * cos(0.05), 0.15 * sin(0.05))
        let recipe = Self.recipe(pickedAt: below) { $0.saturation = -100 }
        #expect(Patch.chroma(try Patch.render(recipe, above)) < 0.15 * 0.3)
    }

    @Test func rangesStayInGamut() throws {
        let recipe = Self.recipe(pickedAt: Self.blueSky, range: 100) {
            $0.saturation = 100
            $0.luminance = 100
            $0.hue = 100
        }
        for color in [Self.blueSky, SIMD3(0.05, 0.1, 0.9), SIMD3(0.3, 0.5, 0.95)] {
            let out = try Patch.render(recipe, color)
            #expect(out.min() >= -0.001 && out.max() <= 1.001, "\(color) → \(out)")
        }
    }
}

struct ColorSamplerTests {
    private static func source(_ color: SIMD3<Double>) throws -> DecodedImage {
        let ciColor = try #require(
            CIColor(red: color.x, green: color.y, blue: color.z, alpha: 1, colorSpace: Patch.space))
        let image = CIImage(color: ciColor).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32))
        return DecodedImage(
            image: image, isRAW: false, originalPixelSize: CGSize(width: 32, height: 32), contentType: .png)
    }

    @Test func samplesTheColorEnteringHSL() async throws {
        let color = SIMD3<Double>(0.6, 0.3, 0.1)
        var recipe = EditRecipe()
        recipe[.hslOrangeSaturation] = -100  // after the sample point: must not matter
        let sampled = try #require(
            await ColorSampler.hslInputColor(recipe: recipe, source: try Self.source(color), at: CGPoint(x: 16, y: 16)))
        let expected = Patch.lab(color)
        #expect(abs(sampled.lightness - expected.l) < 0.003)
        #expect(abs(sampled.a - expected.a) < 0.003 && abs(sampled.b - expected.b) < 0.003)

        recipe[.exposure] = 1  // before HSL: must be included
        let brighter = try #require(
            await ColorSampler.hslInputColor(recipe: recipe, source: try Self.source(color), at: CGPoint(x: 16, y: 16)))
        #expect(brighter.lightness > sampled.lightness + 0.05)
    }

    @Test func pointOutsideTheImageGivesNil() async throws {
        let result = await ColorSampler.hslInputColor(
            recipe: EditRecipe(), source: try Self.source([0.5, 0.5, 0.5]), at: CGPoint(x: 100, y: 5))
        #expect(result == nil)
    }
}
