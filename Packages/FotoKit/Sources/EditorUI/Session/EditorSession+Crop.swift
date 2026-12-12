import CoreImage
import EditModel
import Foundation
import RenderEngine

/// The uncropped edit plus the rect (Core Image coordinates of `image`) the crop keeps.
struct CropZoom {
    let image: CIImage
    let cropRect: CGRect
}

/// Crop intents. The crop box itself lives in the recipe (`recipe.geometry`), so undo,
/// persistence and export all see the same state.
extension EditorSession {
    /// Pixel size of the frame (the original turned by quarter turns); the crop math runs in
    /// this space so aspect ratios are exact.
    var cropImageSize: CGSize {
        recipe.geometry.frameSize(for: source?.originalPixelSize ?? .zero)
    }

    var crop: NormalizedRect { recipe.geometry.crop }
    var cropAspect: CropAspect { recipe.geometry.cropAspect }

    /// Required pixel width ÷ height of the crop box, `nil` for free cropping.
    var cropAspectRatio: Double? {
        cropAspect.pixelAspectRatio(imageSize: cropImageSize)
    }

    var isCropping: Bool { selectedTool == .crop }

    /// The uncropped edit and the crop rect inside it, so the canvas can zoom between the whole
    /// photo and the cropped result. `nil` without a crop or while showing the original.
    var cropZoom: CropZoom? {
        guard let source, !isShowingOriginal, !recipe.geometry.isNeutral,
            let rect = RenderPipeline.cropRect(
                for: crop, in: RenderPipeline.frameExtent(for: source.image.extent, geometry: recipe.geometry))
        else { return nil }
        return CropZoom(
            image: pipeline.apply(recipe, to: source.image, includeCrop: false, renderScale: renderScale),
            cropRect: rect)
    }

    /// Live update while dragging a handle, from the box at the start of the drag. On a
    /// straightened photo the box stops where it would leave the turned photo.
    /// Undo is recorded by `endInteraction(actionName:)`.
    func setCrop(_ crop: NormalizedRect, from start: NormalizedRect? = nil) {
        isShowingOriginal = false
        recipe.geometry.crop = StraightenGeometry.limited(
            from: start ?? self.crop, to: crop, degrees: straighten, imageSize: cropImageSize)
    }

    // MARK: Straighten

    var straighten: Double { recipe.geometry.straighten }

    /// Starts a straighten interaction (slider drag or key step), one undo step.
    func beginStraighten() {
        beginInteraction()
        isStraightening = true
        // Keep the crop from before straightening only while it still explains the current box;
        // after undo, reset or a manual crop the current box is the new starting point.
        if let base = cropBeforeStraighten,
            StraightenGeometry.fitted(base, degrees: straighten, imageSize: cropImageSize) == crop
        {
            return
        }
        cropBeforeStraighten = crop
    }

    /// Live update: turns the photo and fits the box from before straightening onto it (the
    /// largest box of the same shape and center that has no empty corners).
    func setStraighten(_ degrees: Double) {
        let range = GeometryAdjustments.straightenRange
        let degrees = min(max(degrees, range.lowerBound), range.upperBound)
        let base = cropBeforeStraighten ?? crop
        isShowingOriginal = false
        recipe.geometry.straighten = degrees
        recipe.geometry.crop = StraightenGeometry.fitted(base, degrees: degrees, imageSize: cropImageSize)
    }

    func endStraighten() {
        isStraightening = false
        endInteraction(actionName: String(localized: "Straighten", bundle: .module))
    }

    // MARK: Turn, mirror, perspective

    /// Turns the photo by 90° with its crop, as one undo step. Available in every tool.
    public func rotate(clockwise: Bool) {
        changeOrientation(
            recipe.geometry.rotated(clockwise: clockwise),
            actionName: clockwise
                ? String(localized: "Rotate Right", bundle: .module) : String(localized: "Rotate Left", bundle: .module)
        )
    }

    public func flipHorizontally() {
        changeOrientation(
            recipe.geometry.flippedHorizontally(), actionName: String(localized: "Flip Horizontal", bundle: .module))
    }

    public func flipVertically() {
        changeOrientation(
            recipe.geometry.flippedVertically(), actionName: String(localized: "Flip Vertical", bundle: .module))
    }

    private func changeOrientation(_ geometry: GeometryAdjustments, actionName: String) {
        guard source != nil else { return }
        let before = recipe
        isShowingOriginal = false
        recipe.geometry = geometry
        // The box before straightening refers to the old frame.
        cropBeforeStraighten = nil
        registerUndo(restoring: before, actionName: actionName)
    }

    var perspectiveVertical: Double { recipe.geometry.perspectiveVertical }
    var perspectiveHorizontal: Double { recipe.geometry.perspectiveHorizontal }

    /// Live update of a perspective slider. The correction only widens edges, so the crop
    /// stays valid (no empty corners). Undo is recorded by `endInteraction(actionName:)`.
    func setPerspective(vertical: Double? = nil, horizontal: Double? = nil) {
        let range = GeometryAdjustments.perspectiveRange
        isShowingOriginal = false
        if let vertical { recipe.geometry.perspectiveVertical = min(max(vertical, range.lowerBound), range.upperBound) }
        if let horizontal {
            recipe.geometry.perspectiveHorizontal = min(max(horizontal, range.lowerBound), range.upperBound)
        }
    }

    /// Switches the format. The box is refitted to the largest rect of the new format,
    /// centered on the current box.
    func selectCropPreset(_ preset: CropAspect.Preset) {
        let before = recipe
        var aspect = cropAspect
        aspect.preset = preset
        if preset == .original {
            aspect.orientation = cropImageSize.width >= cropImageSize.height ? .landscape : .portrait
        } else if preset.hasOrientation {
            aspect.orientation = CropGeometry.orientation(of: crop, imageSize: cropImageSize)
        }
        applyAspect(aspect)
        registerUndo(restoring: before, actionName: String(localized: "Change Aspect Ratio", bundle: .module))
    }

    func setCropOrientation(_ orientation: CropAspect.Orientation) {
        guard cropAspect.preset.hasOrientation, orientation != cropAspect.orientation else { return }
        let before = recipe
        var aspect = cropAspect
        aspect.orientation = orientation
        applyAspect(aspect)
        registerUndo(restoring: before, actionName: String(localized: "Change Crop Orientation", bundle: .module))
    }

    private func applyAspect(_ aspect: CropAspect) {
        isShowingOriginal = false
        recipe.geometry.cropAspect = aspect
        let fitted = CropGeometry.fitted(
            crop, aspect: aspect.pixelAspectRatio(imageSize: cropImageSize), imageSize: cropImageSize)
        recipe.geometry.crop = StraightenGeometry.fitted(fitted, degrees: straighten, imageSize: cropImageSize)
    }

    /// `↩`: keep the crop and return to the tool used before cropping.
    public func applyCrop() {
        guard isCropping else { return }
        selectedTool = toolBeforeCrop
    }

    /// `Esc`: restore the crop from when the crop tool was entered and leave the tool.
    /// Returns `false` when not cropping, so the caller can treat `Esc` as usual.
    @discardableResult
    public func cancelCrop() -> Bool {
        guard isCropping else { return false }
        if let entry = geometryOnCropEntry, entry != recipe.geometry {
            let before = recipe
            recipe.geometry = entry
            registerUndo(restoring: before, actionName: String(localized: "Cancel Crop", bundle: .module))
        }
        selectedTool = toolBeforeCrop
        return true
    }

    /// Called from `selectedTool`'s observer.
    func selectedToolDidChange(from oldTool: EditorTool) {
        guard oldTool != selectedTool else { return }
        if selectedTool == .crop {
            geometryOnCropEntry = recipe.geometry
            toolBeforeCrop = oldTool
        } else if oldTool == .crop {
            geometryOnCropEntry = nil
        }
    }
}
