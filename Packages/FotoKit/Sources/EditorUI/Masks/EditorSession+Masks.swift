import CoreImage
import CoreImage.CIFilterBuiltins
import DesignSystem
import EditModel
import Foundation

/// Mask intents. Live changes (drags, painting) are grouped into one undo step with
/// `beginInteraction()` / `endInteraction(actionName:)`; discrete changes register their own.
extension EditorSession {
    public var selectedMask: LocalAdjustmentMask? {
        maskEditing.selectedMaskID.flatMap(mask)
    }

    public func mask(_ id: UUID) -> LocalAdjustmentMask? {
        recipe.masks.first { $0.id == id }
    }

    // MARK: Add, remove, select

    public func addMask(_ shape: MaskShape, actionName: String) {
        let before = recipe
        let number = recipe.masks.count + 1
        let mask = LocalAdjustmentMask(name: "\(shape.title) \(number)", components: [shape.defaultComponent])
        isShowingOriginal = false
        recipe.masks.append(mask)
        maskEditing.selectedMaskID = mask.id
        // Like selecting a mask: show its area until its adjustments are changed.
        maskEditing.isOverlayVisible = true
        registerUndo(restoring: before, actionName: actionName)
        // An object mask is named after what it picks, which a generic "Object 2" cannot say:
        // its name field opens with the name selected, so typing and Return name it at once.
        // SPEC: only object masks; gradients, brush and lasso keep their generic names.
        if shape == .object { beginRenamingMask(mask.id) }
    }

    /// A click on a mask in the list: selects it and shows its area in red again, even if it was
    /// already selected. The red disappears once the mask's adjustments change (`hideMaskOverlay`).
    public func selectMask(_ id: UUID) {
        maskEditing.selectedMaskID = id
        maskEditing.isOverlayVisible = true
    }

    /// Hides the red overlay so the effect being edited is visible (adjustment and opacity sliders).
    /// Drawing the mask (brush, lasso, handles, picking objects) keeps it, since it shows the selection.
    func hideMaskOverlay() {
        if maskEditing.isOverlayVisible {
            maskEditing.isOverlayVisible = false
        }
    }

    public func deleteMask(_ id: UUID, actionName: String) {
        let before = recipe
        recipe.masks.removeAll { $0.id == id }
        if maskEditing.selectedMaskID == id {
            maskEditing.selectedMaskID = recipe.masks.last?.id
        }
        registerUndo(restoring: before, actionName: actionName)
    }

    public func removeAllMasks(actionName: String) {
        let before = recipe
        recipe.masks = []
        maskEditing.selectedMaskID = nil
        registerUndo(restoring: before, actionName: actionName)
    }

    // MARK: Change

    /// Live change, e.g. while dragging a handle. Undo is recorded by `endInteraction()`.
    public func updateMask(_ id: UUID, _ change: (inout LocalAdjustmentMask) -> Void) {
        guard let index = recipe.masks.firstIndex(where: { $0.id == id }) else { return }
        isShowingOriginal = false
        change(&recipe.masks[index])
    }

    /// A discrete change (toggle, button) as its own undo step.
    public func changeMask(_ id: UUID, actionName: String, _ change: (inout LocalAdjustmentMask) -> Void) {
        let before = recipe
        updateMask(id, change)
        registerUndo(restoring: before, actionName: actionName)
    }

    public func maskValue(_ parameter: ParameterID, of id: UUID) -> Double {
        mask(id)?.adjustments[parameter] ?? ParameterDescriptor.descriptor(for: parameter).neutral
    }

    public func setMaskValue(_ value: Double, for parameter: ParameterID, of id: UUID) {
        hideMaskOverlay()
        updateMask(id) { $0.adjustments[parameter] = value }
    }

    /// Live change of the mask's first (shape) component.
    func updateShape(of id: UUID, _ change: (inout MaskComponent.Kind) -> Void) {
        updateMask(id) { mask in
            guard !mask.components.isEmpty else { return }
            change(&mask.components[0].kind)
        }
    }

    // MARK: Brush

    /// Starts a stroke with the current brush settings. Ends with `endBrushStroke(actionName:)`.
    public func beginBrushStroke(at point: NormalizedPoint) {
        guard let id = maskEditing.selectedMaskID else { return }
        beginInteraction()
        maskEditing.isPainting = true
        let stroke = BrushMask.Stroke(
            points: [point], radius: maskEditing.brushRadius, feather: maskEditing.brushFeather,
            flow: maskEditing.brushFlow, isEraser: maskEditing.isErasing)
        updateShape(of: id) { kind in
            guard case .brush(var brush) = kind else { return }
            brush.strokes.append(stroke)
            kind = .brush(brush)
        }
    }

    public func continueBrushStroke(to point: NormalizedPoint) {
        guard maskEditing.isPainting, let id = maskEditing.selectedMaskID else { return }
        updateShape(of: id) { kind in
            guard case .brush(var brush) = kind, var stroke = brush.strokes.popLast() else { return }
            // Skip points closer than a tenth of the brush radius: invisible, but they would
            // bloat the recipe on slow drags.
            if let last = stroke.points.last,
                hypot(point.x - last.x, point.y - last.y) < stroke.radius / 1000
            {
                brush.strokes.append(stroke)
                return
            }
            stroke.points.append(point)
            brush.strokes.append(stroke)
            kind = .brush(brush)
        }
    }

    public func endBrushStroke(actionName: String) {
        guard maskEditing.isPainting else { return }
        maskEditing.isPainting = false
        endInteraction(actionName: actionName)
    }

    // MARK: Lasso

    /// Adds a closed outline drawn on the canvas to a lasso mask, as one undo step.
    /// Points closer together than `lassoPointSpacing` are dropped; an outline that does not
    /// enclose an area (fewer than three points) is ignored.
    public func addLassoRegion(
        _ points: [NormalizedPoint], to id: UUID, isSubtracting: Bool, actionName: String
    ) {
        var thinned: [NormalizedPoint] = []
        for point in points {
            if let last = thinned.last, hypot(point.x - last.x, point.y - last.y) < Self.lassoPointSpacing {
                continue
            }
            thinned.append(point)
        }
        let region = LassoMask.Region(points: thinned, isSubtracting: isSubtracting)
        guard region.enclosesArea else { return }
        changeMask(id, actionName: actionName) { mask in
            guard !mask.components.isEmpty, case .lasso(var lasso) = mask.components[0].kind else { return }
            lasso.regions.append(region)
            mask.components[0].kind = .lasso(lasso)
        }
    }

    /// Smallest distance between stored lasso points (fraction of width/height): finer than
    /// anyone can draw, but keeps slow drags from bloating the recipe.
    static let lassoPointSpacing = 0.002

    // MARK: Overlay

    /// Tints the selected mask's area red when the overlay is on (DESIGN_GUIDELINES.md §3.1).
    func maskOverlay(on image: CIImage) -> CIImage {
        // Subject masks render once Vision has run; reading the revision re-renders then.
        _ = maskEditing.segmentationRevision
        prepareSegmentationIfNeeded()
        prepareObjectMasksIfNeeded()
        let image = hoveredObjectHighlight(on: image)
        guard selectedTool == .masks, maskEditing.isOverlayVisible, var mask = selectedMask else { return image }
        // Show the shape even while the mask is switched off.
        mask.isEnabled = true
        let maskImage = pipeline.maskImage(for: mask, recipe: recipe, renderedExtent: image.extent)
        let tint = CIImage(color: CIColor(cgColor: .maskOverlay)).cropped(to: image.extent)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = tint.composited(over: image)
        blend.backgroundImage = image
        blend.maskImage = maskImage
        return blend.outputImage ?? image
    }
}
