import Foundation

/// The aspect-ratio constraint of the crop box (PRODUCT_SPEC.md §5, DESIGN_GUIDELINES.md §5).
///
/// Stored in the recipe so the chosen format survives reopening a photo and is undoable.
public struct CropAspect: Codable, Sendable, Hashable {
    /// Raw values are persisted and must never change.
    public enum Preset: String, Codable, Sendable, CaseIterable {
        /// No constraint: every edge moves independently.
        case free
        /// The aspect ratio of the photo itself.
        case original
        case square
        case ratio5x4
        case ratio4x3
        case ratio3x2
        case ratio16x9

        /// Long side : short side, `nil` for `free` and `original` (depends on the photo).
        public var longToShort: (long: Int, short: Int)? {
            switch self {
            case .free, .original: nil
            case .square: (1, 1)
            case .ratio5x4: (5, 4)
            case .ratio4x3: (4, 3)
            case .ratio3x2: (3, 2)
            case .ratio16x9: (16, 9)
            }
        }

        /// Whether switching between portrait and landscape changes anything.
        public var hasOrientation: Bool {
            self != .free && self != .square
        }
    }

    public enum Orientation: String, Codable, Sendable, CaseIterable {
        case landscape
        case portrait
    }

    public var preset: Preset
    public var orientation: Orientation

    public init(preset: Preset = .free, orientation: Orientation = .landscape) {
        self.preset = preset
        self.orientation = orientation
    }

    /// Required width ÷ height of the crop **in pixels**, or `nil` when unconstrained.
    public func pixelAspectRatio(imageSize: CGSize) -> Double? {
        let ratio: Double
        switch preset {
        case .free:
            return nil
        case .original:
            guard imageSize.width > 0, imageSize.height > 0 else { return nil }
            let long = Double(max(imageSize.width, imageSize.height))
            let short = Double(min(imageSize.width, imageSize.height))
            ratio = long / short
        default:
            guard let parts = preset.longToShort else { return nil }
            ratio = Double(parts.long) / Double(parts.short)
        }
        return orientation == .landscape ? ratio : 1 / ratio
    }
}
