import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Behaviour of the HSL and color grading tools, measured on solid color patches.
struct ColorGradingRenderTests {
    @Test func kernelCompiles() {
        #expect(ColorGradingKernel.kernel != nil)
    }

    @Test func neutralGradingIsIdentityAndSkipped() throws {
        var recipe = EditRecipe()
        recipe[.gradingBalance] = 40
        recipe[.gradingBlending] = 80
        recipe[.gradingShadowsHue] = 200  // no saturation: no effect
        let input = SIMD3<Double>(0.3, 0.2, 0.1)
        let out = try Patch.render(recipe, input)
        #expect(Patch.distance(out, input) < 0.002)
    }

    @Test func shadowsWheelTintsDarkTonesOnly() throws {
        var recipe = EditRecipe()
        recipe[.gradingShadowsHue] = 220  // blue
        recipe[.gradingShadowsSaturation] = 80
        let dark = try Patch.render(recipe, [0.02, 0.02, 0.02])
        let bright = try Patch.render(recipe, [0.8, 0.8, 0.8])
        #expect(dark.z > dark.x * 1.3, "dark grey turns blue: \(dark)")
        #expect(abs(bright.z - bright.x) < 0.01, "bright grey stays neutral: \(bright)")
    }

    @Test func highlightsWheelTintsBrightTonesOnly() throws {
        var recipe = EditRecipe()
        recipe[.gradingHighlightsHue] = 40  // orange
        recipe[.gradingHighlightsSaturation] = 80
        let bright = try Patch.render(recipe, [0.7, 0.7, 0.7])
        let dark = try Patch.render(recipe, [0.01, 0.01, 0.01])
        #expect(bright.x > bright.z * 1.1, "bright grey turns warm: \(bright)")
        #expect(abs(dark.x - dark.z) < 0.002, "dark grey stays neutral: \(dark)")
    }

    @Test func wheelHueMatchesTheWheel() throws {
        // 0° red, 120° green, 240° blue – the grade takes the hue drawn on the wheel.
        for (hue, channel) in [(0.0, 0), (120.0, 1), (240.0, 2)] {
            var recipe = EditRecipe()
            recipe[.gradingGlobalHue] = hue
            recipe[.gradingGlobalSaturation] = 60
            let out = try Patch.render(recipe, [0.18, 0.18, 0.18])
            let values = [out.x, out.y, out.z]
            #expect(values.max() == values[channel], "hue \(hue): \(out)")
        }
    }

    @Test func gradingKeepsBlackBlackAndLightness() throws {
        var recipe = EditRecipe()
        recipe[.gradingGlobalHue] = 30
        recipe[.gradingGlobalSaturation] = 100
        let black = try Patch.render(recipe, [0, 0, 0])
        #expect(black.max() < 0.001)
        let grey = SIMD3<Double>(0.18, 0.18, 0.18)
        let out = try Patch.render(recipe, grey)
        #expect(abs(Patch.lightness(out) - Patch.lightness(grey)) < 0.01)
    }

    @Test func wheelLuminanceBrightensItsRange() throws {
        var recipe = EditRecipe()
        recipe[.gradingShadowsLuminance] = 100
        #expect(try Patch.render(recipe, [0.02, 0.02, 0.02]).x > 0.025)
        #expect(abs(try Patch.render(recipe, [0.8, 0.8, 0.8]).x - 0.8) < 0.01)
    }

    @Test func balanceMovesTheSplit() throws {
        // A grey gets more of the highlight color when balance favours highlights.
        func warmth(_ grey: Double, balance: Double) throws -> Double {
            var recipe = EditRecipe()
            recipe[.gradingHighlightsHue] = 40
            recipe[.gradingHighlightsSaturation] = 100
            recipe[.gradingBalance] = balance
            let out = try Patch.render(recipe, [grey, grey, grey])
            return out.x - out.z
        }
        #expect(try warmth(0.18, balance: 100) > warmth(0.18, balance: 0) + 0.01)
        #expect(try warmth(0.45, balance: -100) < warmth(0.45, balance: 0) - 0.01)
    }

    @Test func wheelRimGivesAStrongCast() throws {
        // At the rim of the wheel the cast must be strong, also in the shadows (cf. Resolve).
        var recipe = EditRecipe()
        recipe[.gradingGlobalHue] = 210
        recipe[.gradingGlobalSaturation] = 100
        #expect(Patch.chroma(try Patch.render(recipe, [0.18, 0.18, 0.18])) > 0.15)
        recipe = EditRecipe()
        recipe[.gradingShadowsHue] = 210
        recipe[.gradingShadowsSaturation] = 100
        #expect(Patch.chroma(try Patch.render(recipe, [0.02, 0.02, 0.02])) > 0.08)
        // Half way out stays moderate, so fine control near the centre remains possible.
        recipe = EditRecipe()
        recipe[.gradingGlobalHue] = 210
        recipe[.gradingGlobalSaturation] = 20
        #expect(Patch.chroma(try Patch.render(recipe, [0.18, 0.18, 0.18])) < 0.05)
    }

    @Test func gradingStaysInGamut() throws {
        var recipe = EditRecipe()
        recipe[.gradingGlobalHue] = 240
        recipe[.gradingGlobalSaturation] = 100
        recipe[.gradingHighlightsLuminance] = 100
        for color in [SIMD3<Double>(0.9, 0.1, 0.05), [0.95, 0.95, 0.95], [0.05, 0.6, 0.1]] {
            let out = try Patch.render(recipe, color)
            #expect(out.min() >= -0.001 && out.max() <= 1.001, "\(color) → \(out)")
        }
    }

    @Test func gradingIsMonotonicInLightness() throws {
        var recipe = EditRecipe()
        recipe[.gradingShadowsLuminance] = -100
        recipe[.gradingHighlightsLuminance] = 100
        var previous = -1.0
        for step in 0...64 {
            let value = pow(Double(step) / 64, 2.2)
            let out = Patch.lightness(try Patch.render(recipe, [value, value, value]))
            #expect(out >= previous - 1e-4, "at \(value)")
            previous = out
        }
    }
}

// MARK: - Helpers

enum Patch {
    static let space = RenderContext.workingColorSpace

    static func render(_ recipe: EditRecipe, _ color: SIMD3<Double>) throws -> SIMD3<Double> {
        let ciColor = try #require(CIColor(red: color.x, green: color.y, blue: color.z, alpha: 1, colorSpace: space))
        let image = CIImage(color: ciColor).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            RenderPipeline().apply(recipe, to: image), toBitmap: &values, rowBytes: 16,
            bounds: CGRect(x: 1, y: 1, width: 1, height: 1), format: .RGBAf, colorSpace: space)
        return SIMD3(Double(values[0]), Double(values[1]), Double(values[2]))
    }

    static func distance(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        let d = a - b
        return (d * d).sum().squareRoot()
    }

    static func lab(_ c: SIMD3<Double>) -> (l: Double, a: Double, b: Double) {
        OKLab.fromLinearSRGB(c.x, c.y, c.z)
    }

    static func lightness(_ c: SIMD3<Double>) -> Double { lab(c).l }

    static func chroma(_ c: SIMD3<Double>) -> Double {
        let v = lab(c)
        return (v.a * v.a + v.b * v.b).squareRoot()
    }

    static func hue(_ c: SIMD3<Double>) -> Double {
        let v = lab(c)
        return atan2(v.b, v.a)
    }
}

struct HSLRenderTests {
    private static let red = SIMD3<Double>(0.8, 0.05, 0.03)
    private static let blueSky = SIMD3<Double>(0.1, 0.3, 0.8)
    private static let green = SIMD3<Double>(0.1, 0.5, 0.08)
    private static let skin = SIMD3<Double>(0.7, 0.42, 0.3)

    @Test func kernelCompiles() {
        #expect(HSLKernel.kernel != nil)
    }

    @Test func neutralHSLIsIdentity() throws {
        let out = try Patch.render(EditRecipe(), Self.blueSky)
        #expect(Patch.distance(out, Self.blueSky) < 0.002)
    }

    @Test func saturationOfOneBandLeavesOthers() throws {
        var recipe = EditRecipe()
        recipe[.hslRedSaturation] = -100
        #expect(Patch.chroma(try Patch.render(recipe, Self.red)) < 0.01)
        let sky = try Patch.render(recipe, Self.blueSky)
        #expect(Patch.distance(sky, Self.blueSky) < 0.002)
        let green = try Patch.render(recipe, Self.green)
        #expect(Patch.distance(green, Self.green) < 0.002)
    }

    @Test func luminanceDarkensTheBandAndKeepsHue() throws {
        var recipe = EditRecipe()
        recipe[.hslBlueLuminance] = -100
        let sky = try Patch.render(recipe, Self.blueSky)
        #expect(Patch.lightness(sky) < Patch.lightness(Self.blueSky) - 0.05)
        #expect(abs(Patch.hue(sky) - Patch.hue(Self.blueSky)) < 0.03)
        // Red is far from blue and must not change.
        #expect(Patch.distance(try Patch.render(recipe, Self.red), Self.red) < 0.002)
    }

    @Test func greysAreNeverChanged() throws {
        var recipe = EditRecipe()
        for band in HSLBand.allCases {
            recipe[.hsl(band, .hue)] = 100
            recipe[.hsl(band, .saturation)] = 100
            recipe[.hsl(band, .luminance)] = 100
        }
        for grey in [0.02, 0.18, 0.7] {
            let out = try Patch.render(recipe, [grey, grey, grey])
            #expect(abs(out.x - grey) < 0.002 && abs(out.z - grey) < 0.002, "\(grey) → \(out)")
        }
    }

    @Test func hueShiftsRedTowardsOrangeAndMagenta() throws {
        var recipe = EditRecipe()
        recipe[.hslRedHue] = 100
        let warmer = try Patch.render(recipe, Self.red)
        #expect(warmer.y > Self.red.y + 0.02, "towards orange: \(warmer)")
        recipe[.hslRedHue] = -100
        let cooler = try Patch.render(recipe, Self.red)
        #expect(cooler.z > Self.red.z + 0.02, "towards magenta: \(cooler)")
    }

    @Test func skinTonesBelongToOrange() throws {
        var recipe = EditRecipe()
        recipe[.hslOrangeSaturation] = -100
        #expect(Patch.chroma(try Patch.render(recipe, Self.skin)) < Patch.chroma(Self.skin) * 0.3)
    }

    @Test func neighbouringBandsBlendSmoothly() throws {
        // Sweep hues at constant lightness/chroma: with only Orange changed, the effect must
        // rise and fall gradually (no jumps between neighbouring samples).
        var recipe = EditRecipe()
        recipe[.hslOrangeLuminance] = -100
        var previous: Double?
        // A hard band edge would jump by the full effect (≈ 0.13); a smooth blend moves < 0.02 per 2°.
        for degrees in stride(from: 0.0, through: 140, by: 2) {
            let angle = degrees * .pi / 180
            let color = Patch.linear(fromOKLab: 0.7, 0.1 * cos(angle), 0.1 * sin(angle))
            let change = Patch.lightness(try Patch.render(recipe, color)) - 0.7
            if let previous {
                #expect(abs(change - previous) < 0.02, "jump at \(degrees)°")
            }
            previous = change
        }
    }

    @Test func saturationIncreaseStaysInGamut() throws {
        var recipe = EditRecipe()
        for band in HSLBand.allCases {
            recipe[.hsl(band, .saturation)] = 100
            recipe[.hsl(band, .luminance)] = 100
        }
        for color in [Self.red, Self.blueSky, Self.green, Self.skin] {
            let out = try Patch.render(recipe, color)
            #expect(out.min() >= -0.001 && out.max() <= 1.001, "\(color) → \(out)")
        }
    }
}

extension Patch {
    /// Linear sRGB for an OKLab color (inverse of `OKLab.fromLinearSRGB`).
    static func linear(fromOKLab l: Double, _ a: Double, _ b: Double) -> SIMD3<Double> {
        let lq = l + 0.3963377774 * a + 0.2158037573 * b
        let mq = l - 0.1055613458 * a - 0.0638541728 * b
        let sq = l - 0.0894841775 * a - 1.2914855480 * b
        let (lc, mc, sc) = (lq * lq * lq, mq * mq * mq, sq * sq * sq)
        return SIMD3(
            4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
            -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
            -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc)
    }
}
