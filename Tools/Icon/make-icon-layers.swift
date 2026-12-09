import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Renders the icon layers (1024×1024, transparent, Display P3) for Icon Composer.
let size = 1024.0
let out = CommandLine.arguments[1]
let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
let center = CGPoint(x: size / 2, y: size / 2)
let radius = 330.0

func p3c(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(colorSpace: p3, components: [r, g, b, a])! }

func layer(_ name: String, draw: (CGContext) -> Void) {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: p3,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx)
    let url = URL(fileURLWithPath: "\(out)/\(name).png")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

// Sunset: deep blue at the bottom → magenta → orange → warm yellow at the top.
let sunsetColors = [p3c(0.16, 0.20, 0.55), p3c(0.62, 0.22, 0.58), p3c(0.98, 0.42, 0.30), p3c(1.0, 0.78, 0.38)]
// Same gradient, desaturated: the "before" half.
let grayColors = [p3c(0.22, 0.22, 0.24), p3c(0.36, 0.36, 0.38), p3c(0.56, 0.56, 0.58), p3c(0.74, 0.74, 0.75)]
let locations: [CGFloat] = [0, 0.38, 0.72, 1]

func half(_ ctx: CGContext, colors: [CGColor], left: Bool) {
    ctx.saveGState()
    let disc = CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
    ctx.addPath(disc)
    ctx.clip()
    ctx.clip(to: left ? CGRect(x: 0, y: 0, width: center.x, height: size) : CGRect(x: center.x, y: 0, width: size / 2, height: size))
    let gradient = CGGradient(colorsSpace: p3, colors: colors as CFArray, locations: locations)!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: center.x, y: center.y - radius), end: CGPoint(x: center.x, y: center.y + radius), options: [])
    // A small sun low on the horizon, so the disc reads as a photo.
    // One sun straddling the divider: colored on the left, gray on the right.
    let sunRadius = 72.0
    let sun = CGRect(x: center.x - 30 - sunRadius, y: center.y + 192 - sunRadius, width: sunRadius * 2, height: sunRadius * 2)
    ctx.setFillColor(left ? p3c(1.0, 0.93, 0.70, 0.95) : p3c(0.90, 0.90, 0.90, 0.9))
    ctx.fillEllipse(in: sun)
    // Hills silhouette at the bottom.
    ctx.setFillColor(left ? p3c(0.10, 0.10, 0.22, 0.85) : p3c(0.15, 0.15, 0.16, 0.85))
    let hills = CGMutablePath()
    hills.move(to: CGPoint(x: center.x - radius, y: center.y - 120))
    hills.addCurve(to: CGPoint(x: center.x + 40, y: center.y - 150), control1: CGPoint(x: center.x - 220, y: center.y - 20), control2: CGPoint(x: center.x - 80, y: center.y - 60))
    hills.addCurve(to: CGPoint(x: center.x + radius, y: center.y - 90), control1: CGPoint(x: center.x + 150, y: center.y - 230), control2: CGPoint(x: center.x + 260, y: center.y - 60))
    hills.addLine(to: CGPoint(x: center.x + radius, y: center.y - radius))
    hills.addLine(to: CGPoint(x: center.x - radius, y: center.y - radius))
    hills.closeSubpath()
    ctx.addPath(hills)
    ctx.fillPath()
    ctx.restoreGState()
}

layer("after") { half($0, colors: sunsetColors, left: true) }
layer("before") { half($0, colors: grayColors, left: false) }
layer("divider") { ctx in
    ctx.setFillColor(p3c(1, 1, 1))
    let line = 22.0
    ctx.addPath(CGPath(roundedRect: CGRect(x: center.x - line / 2, y: center.y - radius - 60, width: line, height: radius * 2 + 120),
                       cornerWidth: line / 2, cornerHeight: line / 2, transform: nil))
    ctx.fillPath()
    let knob = 92.0
    ctx.fillEllipse(in: CGRect(x: center.x - knob, y: center.y - knob, width: knob * 2, height: knob * 2))
    // Chevrons ‹ › cut into the knob.
    ctx.setBlendMode(.clear)
    ctx.setLineWidth(16)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for dir in [-1.0, 1.0] {
        ctx.move(to: CGPoint(x: center.x + dir * 22, y: center.y + 34))
        ctx.addLine(to: CGPoint(x: center.x + dir * 50, y: center.y))
        ctx.addLine(to: CGPoint(x: center.x + dir * 22, y: center.y - 34))
    }
    ctx.strokePath()
}
