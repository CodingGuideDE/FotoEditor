import Foundation

/// OKLab color space (Björn Ottosson, 2020), used by `ParameterMapping` to turn UI hues into
/// engine color directions. Pure math; the render kernels contain the same matrices.
public enum OKLab {
    /// Converts linear sRGB to OKLab (L, a, b).
    public static func fromLinearSRGB(_ r: Double, _ g: Double, _ b: Double) -> (l: Double, a: Double, b: Double) {
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    /// Converts OKLab to linear sRGB (inverse of `fromLinearSRGB`). Out-of-gamut colors give
    /// channels outside 0…1.
    public static func toLinearSRGB(_ lightness: Double, _ a: Double, _ b: Double) -> (r: Double, g: Double, b: Double)
    {
        let l = lightness + 0.3963377774 * a + 0.2158037573 * b
        let m = lightness - 0.1055613458 * a - 0.0638541728 * b
        let s = lightness - 0.0894841775 * a - 1.2914855480 * b
        let (lc, mc, sc) = (l * l * l, m * m * m, s * s * s)
        return (
            4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
            -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
            -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc
        )
    }

    /// Unit (a, b) direction of the fully saturated color with HSV hue `degrees`
    /// (0 = red, 120 = green, 240 = blue), i.e. the hue as drawn on a color wheel.
    public static func direction(forWheelHue degrees: Double) -> (a: Double, b: Double) {
        let (r, g, b) = hsvToSRGB(hue: degrees)
        let lab = fromLinearSRGB(linearize(r), linearize(g), linearize(b))
        let length = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        return length > 0 ? (lab.a / length, lab.b / length) : (0, 0)
    }

    /// Fully saturated, full-value color for an HSV hue, gamma-encoded sRGB 0…1.
    static func hsvToSRGB(hue degrees: Double) -> (Double, Double, Double) {
        let h = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let x = 1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)
        switch Int(h) {
        case 0: return (1, x, 0)
        case 1: return (x, 1, 0)
        case 2: return (0, 1, x)
        case 3: return (0, x, 1)
        case 4: return (x, 0, 1)
        default: return (1, 0, x)
        }
    }

    /// sRGB transfer function, gamma-encoded → linear.
    static func linearize(_ v: Double) -> Double {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
}
