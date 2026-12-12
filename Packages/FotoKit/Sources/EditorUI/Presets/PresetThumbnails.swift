import CoreGraphics
import CoreImage
import EditModel
import Foundation
import MediaIO
import Observation
import RenderEngine
import os

/// Live preset thumbnails: the current photo with its current edit plus each preset
/// (PRODUCT_SPEC.md §8), small and cached. Rendering runs off the main actor.
@MainActor
@Observable
public final class PresetThumbnails {
    /// Thumbnail per preset ID.
    public private(set) var images: [String: CGImage] = [:]

    /// Long edge of the thumbnails in pixels (2 columns in the inspector at 2× scale).
    nonisolated static let pixelSize: CGFloat = 280

    @ObservationIgnored private var renderedKey: Key?
    @ObservationIgnored private var smallSource: (id: ObjectIdentifier, image: CGImage)?
    private static let signposter = OSSignposter(subsystem: "com.fotoeditor.app", category: "EditorUI")

    private struct Key: Equatable {
        let source: ObjectIdentifier
        let base: EditRecipe
        /// Own presets can be added, renamed and deleted.
        let presets: [Preset]
    }

    public init() {}

    /// Renders all thumbnails for `base` (the recipe without a preset) if anything changed.
    /// Cancellable: a newer call (e.g. after another edit) replaces this one.
    func update(source: DecodedImage, base: EditRecipe, presets: [Preset]) async {
        let key = Key(source: ObjectIdentifier(source.image), base: base, presets: presets)
        guard key != renderedKey else { return }

        if smallSource?.id != key.source {
            guard let small = await Self.downscaled(source.image) else { return }
            smallSource = (key.source, small)
        }
        guard let small = smallSource?.image, !Task.isCancelled else { return }
        let scale = source.originalPixelSize.width > 0 ? CGFloat(small.width) / source.originalPixelSize.width : 1

        let state = Self.signposter.beginInterval("presets.thumbnails")
        defer { Self.signposter.endInterval("presets.thumbnails", state) }
        var rendered: [String: CGImage] = [:]
        for preset in presets {
            guard !Task.isCancelled else { return }
            rendered[preset.id] = await ThumbnailRenderer.render(
                small, recipe: base.applying(preset, intensity: 100), renderScale: scale)
        }
        images = rendered
        renderedKey = key
    }

    /// The preview source at thumbnail size, decoded once per photo.
    @concurrent
    private static func downscaled(_ image: CIImage) async -> CGImage? {
        let extent = image.extent
        let longEdge = max(extent.width, extent.height)
        guard longEdge > 0 else { return nil }
        let scale = min(1, pixelSize / longEdge)
        let small = image.applyingFilter(
            "CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1])
        return RenderContext.shared.ciContext.createCGImage(
            small, from: small.extent.integral, format: .RGBAh, colorSpace: RenderContext.workingColorSpace)
    }
}
