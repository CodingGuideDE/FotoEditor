import Foundation

/// A rectangle in normalized image coordinates (0…1), origin **top-left**, y pointing down.
///
/// Coordinates refer to the oriented original image (after EXIF orientation, before any
/// geometry adjustment), so they are independent of the preview or export resolution.
public struct NormalizedRect: Codable, Sendable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The whole image.
    public static let full = NormalizedRect(x: 0, y: 0, width: 1, height: 1)

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }

    /// Rectangle in pixels of an image of `imageSize` (still top-left origin).
    func pixelRect(in imageSize: CGSize) -> PixelRect {
        let width = Double(imageSize.width)
        let height = Double(imageSize.height)
        return PixelRect(x: x * width, y: y * height, width: self.width * width, height: self.height * height)
    }

    /// Inverse of `pixelRect(in:)`, clamped to the unit square.
    init(pixelRect rect: PixelRect, in imageSize: CGSize) {
        let width = Double(imageSize.width)
        let height = Double(imageSize.height)
        guard width > 0, height > 0 else {
            self = .full
            return
        }
        // Snap floating-point noise (e.g. 0.9999999999 from aspect math) so a full-image
        // crop compares equal to `.full` and stays neutral.
        func snapped(_ value: Double) -> Double {
            abs(value - value.rounded()) < 1e-9 ? value.rounded() : value
        }
        let minX = snapped(Swift.min(Swift.max(rect.x / width, 0), 1))
        let minY = snapped(Swift.min(Swift.max(rect.y / height, 0), 1))
        let maxX = snapped(Swift.min(Swift.max(rect.maxX / width, minX), 1))
        let maxY = snapped(Swift.min(Swift.max(rect.maxY / height, minY), 1))
        self.init(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Pixel-space rectangle (top-left origin) for crop math. `CGRect`'s geometry API needs
/// CoreGraphics, which `EditModel` deliberately does not import.
struct PixelRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var maxX: Double { x + width }
    var maxY: Double { y + height }
    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
}
