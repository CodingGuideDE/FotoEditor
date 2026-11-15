import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

// Temporary diagnostics – removed after analysis.
struct ZZDiagnosticsTests {
    private let space = RenderContext.workingColorSpace

    private func render(_ recipe: EditRecipe, _ c: SIMD3<Double>) -> SIMD3<Float> {
        let color = CIColor(red: c.x, green: c.y, blue: c.z, alpha: 1, colorSpace: space)!
        let image = RenderPipeline().apply(recipe, to: CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4)))
        var v = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(image, toBitmap: &v, rowBytes: 16, bounds: CGRect(x: 1, y: 1, width: 1, height: 1), format: .RGBAf, colorSpace: space)
        return SIMD3(v[0], v[1], v[2])
    }

    private func y(_ c: SIMD3<Float>) -> Float { 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z }

    @Test func dump() {
        let samples: [(String, SIMD3<Double>)] = [
            ("black.02", [0.02, 0.02, 0.02]), ("grey.18", [0.18, 0.18, 0.18]), ("grey.60", [0.6, 0.6, 0.6]),
            ("sky", [0.05, 0.2, 0.75]), ("skin", [0.6, 0.35, 0.22]), ("red", [0.8, 0.05, 0.03]),
        ]
        var out = ""
        for p in ParameterID.allCases {
            for v in (p == .exposure ? [-1.0, 1.0] : [-100.0, 100.0]) {
                var r = EditRecipe()
                r[p] = v
                out += "\(p.rawValue) \(v):"
                for (name, c) in samples {
                    let i = SIMD3<Float>(Float(c.x), Float(c.y), Float(c.z))
                    let o = render(r, c)
                    out += String(format: " %@ Y %.3f→%.3f (%.2f,%.2f,%.2f)", name, y(i), y(o), o.x, o.y, o.z)
                }
                out += "\n"
            }
        }
        print("DIAG\n" + out)
    }
}
