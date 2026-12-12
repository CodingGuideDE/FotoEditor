import CoreImage
import EditModel

/// The last "before" image of the split view, so zooming or moving a slider doesn't rebuild it
/// and the canvas can keep its cached render.
@MainActor
final class CompareImageCache {
    struct Key: Equatable {
        let source: ObjectIdentifier
        let geometry: GeometryAdjustments
        let renderScale: CGFloat
    }

    var entry: (key: Key, image: CIImage)?
}

extension EditorSession {
    /// The split is offered wherever the canvas shows the finished photo; not while cropping,
    /// where it shows the whole photo with the crop box.
    public var canCompare: Bool { source != nil && selectedTool != .crop }

    /// Left side of the before/after split: the photo with only its crop, rotation and
    /// perspective, so both halves line up. `nil` while the split is off or not possible, or
    /// while the original is held (`\`), which shows the whole photo unedited.
    public var compareImage: CIImage? {
        guard isComparing, canCompare, !isShowingOriginal, let source else { return nil }
        let key = CompareImageCache.Key(
            source: ObjectIdentifier(source.image), geometry: recipe.geometry, renderScale: renderScale)
        if let entry = compareCache.entry, entry.key == key { return entry.image }
        var before = EditRecipe()
        before.geometry = recipe.geometry
        let image = pipeline.apply(before, to: source.image, includeCrop: true, renderScale: renderScale)
        compareCache.entry = (key, image)
        return image
    }
}
