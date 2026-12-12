import CoreImage
import EditModel
import Foundation
import MediaIO
import Observation
import RenderEngine
import os

/// State of one open photo: recipe, undo, selected tool and the decoded preview source.
///
/// Views read from the session and send intents; they never mutate the recipe directly.
@MainActor
@Observable
public final class EditorSession {
    public let url: URL
    public var fileName: String { url.lastPathComponent }

    /// Settable within EditorUI so feature intents can live in their own files (EditorSession+Masks).
    public internal(set) var recipe = EditRecipe() {
        didSet {
            if recipe != oldValue { onRecipeChange?(recipe) }
        }
    }
    /// Called after every change of the recipe (slider moves, undo, reset), e.g. to schedule saving.
    @ObservationIgnored public var onRecipeChange: (@MainActor (EditRecipe) -> Void)?
    public var selectedTool: EditorTool = .light {
        didSet {
            if selectedTool != .hsl { isPickingHSLColor = false }
            // The white balance pipette belongs to the Color panel or to a mask's Color section.
            if selectedTool != oldValue { isPickingWhiteBalance = false }
            // The crop tool shows the whole photo with its own box; it always starts at "fit".
            if selectedTool == .crop { viewport = .fit }
            selectedToolDidChange(from: oldValue)
        }
    }
    /// HSL pipette active: the next click on the photo picks a color range.
    public var isPickingHSLColor = false {
        didSet { if isPickingHSLColor { isPickingWhiteBalance = false } }
    }
    /// White balance pipette active: the next click sets white balance so that spot turns neutral
    /// (EditorSession+WhiteBalance).
    public var isPickingWhiteBalance = false {
        didSet { if isPickingWhiteBalance { isPickingHSLColor = false } }
    }
    /// Last result of auto white balance, so the Color panel can show "Auto" while it is applied.
    @ObservationIgnored var autoWhiteBalance: WhiteBalanceSolver.Result?
    /// Band or picked color range edited by the HSL panel.
    public var hslSelection: HSLSelection = .band(.red)
    /// Curve shown in the Curves panel.
    public var curveChannel: CurveChannel = .rgb
    public var isShowingOriginal = false
    /// Before/after split on the canvas (toolbar, Y): left of the line the photo is shown without
    /// adjustments (EditorSession+Compare).
    public var isComparing = false
    @ObservationIgnored let compareCache = CompareImageCache()
    /// Selected mask, overlay and brush settings of the mask tool.
    public let maskEditing = MaskEditingState()
    /// Live thumbnails of the presets panel; kept while the photo is open (EditorSession+Presets).
    public let presetThumbnails = PresetThumbnails()
    /// Histogram of the canvas image and the clipping overlay (EditorSession+Histogram).
    public let histogramState = HistogramState()
    /// Collection shown in the presets panel.
    public var presetCollection: PresetCollection = .natural
    /// Presents the export sheet (toolbar button, File ▸ Export… ⇧⌘E).
    public var isExportPresented = false
    /// Presents the sheet that saves the edit as an own preset (presets panel).
    public var isSavePresetPresented = false
    /// Zoom and pan of the canvas (EditorSession+Zoom).
    public internal(set) var viewport = CanvasViewport.fit
    /// Canvas size in points and the screen's scale, reported by the editor view; zoom
    /// commands and the zoom percentage need them.
    var canvasSize: CGSize = .zero
    /// The canvas in window coordinates (SwiftUI's global space), for the open and close zoom
    /// between library and editor (EditorSession+Transition).
    public internal(set) var canvasFrame: CGRect = .zero
    /// `true` once the canvas has finished drawing the photo for the first time. The open zoom
    /// keeps the thumbnail on top until then, so the photo never pops in after a black canvas.
    public internal(set) var hasPresentedPhoto = false
    var displayScale: CGFloat = 2

    public private(set) var isLoading = true
    public private(set) var loadError: String?
    /// Settable within the module for tests; set by `load()`.
    public internal(set) var source: DecodedImage?

    /// Set by the editor view from the window's environment.
    @ObservationIgnored public var undoManager: UndoManager?

    @ObservationIgnored private var recipeBeforeInteraction: EditRecipe?
    /// Last graph built by `displayImage` and what it was built from (see there).
    @ObservationIgnored private var displayImageCache: (key: DisplayImageKey, image: CIImage)?
    /// Crop state when the crop tool was entered; `Esc` restores it (see EditorSession+Crop).
    @ObservationIgnored var geometryOnCropEntry: GeometryAdjustments?
    @ObservationIgnored var toolBeforeCrop: EditorTool = .light
    /// `true` while the straighten slider is dragged; the crop overlay shows a finer grid.
    var isStraightening = false
    /// The crop the user set before straightening, so turning back towards 0° lets the box grow
    /// again (EditorSession+Crop).
    @ObservationIgnored var cropBeforeStraighten: NormalizedRect?
    @ObservationIgnored private let access: SecurityScopedAccess
    @ObservationIgnored private let renderService: RenderService
    @ObservationIgnored let pipeline = RenderPipeline()
    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    /// TODO(M1): derive from canvas size × backing scale and zoom level.
    public static let previewMaxPixelSize: CGFloat = 3072

    /// The photo's edit versions. The active version's edit is `recipe`, which is newer than
    /// the copy in the set (EditorSession+Versions, `currentVersions`).
    public internal(set) var versionSet: EditVersionSet
    /// The versions popover asks for a new name; single-key shortcuts are off meanwhile.
    public var renamingVersionID: UUID?

    /// - Parameters:
    ///   - recipe: The saved edit to continue from (neutral for an unedited photo).
    ///   - versions: All edit versions; its active one must hold `recipe`. `nil` = one version.
    public init(
        url: URL, recipe: EditRecipe = EditRecipe(), versions: EditVersionSet? = nil,
        renderService: RenderService = RenderService()
    ) {
        self.url = url
        self.recipe = recipe
        self.versionSet = versions ?? EditVersionSet(recipe: recipe)
        self.access = SecurityScopedAccess(url: url)
        self.renderService = renderService
    }

    /// Ends editing: finishes a running slider interaction and removes this session's undo
    /// steps, which would otherwise act on a photo that is no longer open.
    /// Returns the final recipe for the caller to persist.
    @discardableResult
    public func close() -> EditRecipe {
        recipeBeforeInteraction = nil
        onRecipeChange = nil
        undoManager?.removeAllActions(withTarget: self)
        return recipe
    }

    /// Replaces the edit without undo, e.g. when another version becomes active: undo steps of
    /// the previous edit must not act on this one.
    func replaceRecipeStartingFresh(_ newRecipe: EditRecipe) {
        recipeBeforeInteraction = nil
        undoManager?.removeAllActions(withTarget: self)
        isShowingOriginal = false
        recipe = newRecipe
    }

    // MARK: Loading

    public func load() async {
        isLoading = true
        loadError = nil
        do {
            source = try await renderService.previewSource(for: url, maxPixelSize: Self.previewMaxPixelSize)
        } catch {
            logger.error("Failed to open image: \(error.localizedDescription, privacy: .public)")
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    // MARK: Rendering

    /// Core Image graph for the canvas, evaluated by the canvas on draw.
    ///
    /// The graph is kept as long as nothing it depends on changes. Zoom and pan re-run the
    /// editor view's body many times per second; returning the same image lets the canvas reuse
    /// its cached render (`CanvasMTKView`) instead of running the whole pipeline per frame.
    public var displayImage: CIImage? {
        guard let source else { return nil }
        guard !isShowingOriginal else { return source.image }
        let key = DisplayImageKey(
            source: ObjectIdentifier(source.image), recipe: recipe,
            // The crop tool shows the whole photo with the crop box on top; every other tool
            // shows only the cropped result, filling the canvas.
            includesCrop: selectedTool != .crop,
            overlayMaskID: selectedTool == .masks && maskEditing.isOverlayVisible ? maskEditing.selectedMaskID : nil,
            // Subject masks: a finished detection and the object under the pointer change the image.
            maskDetectionRevision: maskEditing.segmentationRevision,
            hoveredObject: selectedTool == .masks ? maskEditing.hoveredObject : nil,
            showsClipping: histogramState.isShowingClipping)
        if let cache = displayImageCache, cache.key == key { return cache.image }
        // Clipping is judged on the edited photo; the mask overlay goes on top of it.
        let image = maskOverlay(
            on: clippingOverlay(
                on: pipeline.apply(recipe, to: source.image, includeCrop: key.includesCrop, renderScale: renderScale)))
        displayImageCache = (key, image)
        return image
    }

    /// Preview pixels per original pixel; scales sharpening and noise reduction radii. Depends only
    /// on the source, which is part of the display image cache key.
    var renderScale: CGFloat {
        guard let source, source.originalPixelSize.width > 0 else { return 1 }
        return source.image.extent.width / source.originalPixelSize.width
    }

    // MARK: Editing intents

    /// The value the tool panels show: the selected mask's while one is edited
    /// (EditorSession+MaskTarget), otherwise the photo's.
    public func value(of parameter: ParameterID) -> Double {
        editsTargetMask(parameter.group) ? adjustments[parameter] : recipe[parameter]
    }

    /// Live update, e.g. while dragging. Undo is recorded by `endInteraction()`.
    public func setValue(_ value: Double, for parameter: ParameterID) {
        isShowingOriginal = false
        if editsTargetMask(parameter.group) {
            adjustments[parameter] = value
        } else {
            recipe[parameter] = value
        }
    }

    public func beginInteraction() {
        if recipeBeforeInteraction == nil {
            recipeBeforeInteraction = recipe
        }
    }

    public func endInteraction(actionName: String) {
        guard let before = recipeBeforeInteraction else { return }
        recipeBeforeInteraction = nil
        registerUndo(restoring: before, actionName: actionName)
    }

    /// Resets `group` of the edited mask or, without one, of the photo.
    public func reset(_ group: AdjustmentGroup, actionName: String) {
        let before = recipe
        if editsTargetMask(group) {
            adjustments.reset(group)
        } else {
            recipe.reset(group)
        }
        registerUndo(restoring: before, actionName: actionName)
    }

    public func resetAll(actionName: String) {
        let before = recipe
        recipe = EditRecipe()
        registerUndo(restoring: before, actionName: actionName)
    }

    // MARK: HSL color ranges

    /// `false` once the maximum number of picked color ranges exists.
    public var canAddHSLColorRange: Bool {
        adjustments.hsl.colorRanges.count < HSLAdjustments.maximumColorRanges
    }

    public func hslColorRange(_ id: UUID) -> HSLColorRange? {
        adjustments.hsl.colorRanges.first { $0.id == id }
    }

    /// Picks the color at `point` (Core Image coordinates of `displayImage`) and adds a color
    /// range around it, selected for editing. Sampling runs off the main actor. While a mask is
    /// edited, the color is read as the mask's HSL adjustments receive it and the range is the mask's.
    public func pickHSLColor(at point: CGPoint, actionName: String) async {
        isPickingHSLColor = false
        guard let source, canAddHSLColorRange else { return }
        let maskID = targetMaskID
        let sampled =
            if let maskID {
                await ColorSampler.hslInputColor(
                    mask: maskID, recipe: recipe, source: source, pipeline: pipeline, at: point)
            } else {
                await ColorSampler.hslInputColor(recipe: recipe, source: source, at: point)
            }
        // The target may have changed while sampling; the range belongs to where it was picked.
        guard let color = sampled, targetMaskID == maskID, canAddHSLColorRange else { return }
        let range = HSLColorRange(lightness: color.lightness, a: color.a, b: color.b)
        let before = recipe
        isShowingOriginal = false
        adjustments.hsl.colorRanges.append(range)
        hslSelection = .colorRange(range.id)
        registerUndo(restoring: before, actionName: actionName)
    }

    /// Live update of a picked range, e.g. while dragging. Undo is recorded by `endInteraction()`.
    public func updateHSLColorRange(_ id: UUID, _ change: (inout HSLColorRange) -> Void) {
        guard let index = adjustments.hsl.colorRanges.firstIndex(where: { $0.id == id }) else { return }
        isShowingOriginal = false
        change(&adjustments.hsl.colorRanges[index])
    }

    public func removeHSLColorRange(_ id: UUID, actionName: String) {
        let before = recipe
        adjustments.hsl.colorRanges.removeAll { $0.id == id }
        if hslSelection == .colorRange(id) { hslSelection = .band(.red) }
        registerUndo(restoring: before, actionName: actionName)
    }

    public func isModified(_ tool: EditorTool) -> Bool {
        if tool == .masks { return !recipe.masks.isEmpty }
        if tool == .presets { return recipe.look != nil }
        guard let group = tool.adjustmentGroup else { return false }
        // While a mask is edited, the dots show what the tabs would change: the mask's groups.
        return !(editsTargetMask(group) ? adjustments : recipe).isNeutral(group)
    }

    // MARK: Undo

    func registerUndo(restoring previous: EditRecipe, actionName: String) {
        guard previous != recipe, let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { session in
            MainActor.assumeIsolated {
                let current = session.recipe
                session.recipe = previous
                session.registerUndo(restoring: current, actionName: actionName)
            }
        }
        undoManager.setActionName(actionName)
    }
}

/// Everything `EditorSession.displayImage` is built from.
private struct DisplayImageKey: Equatable {
    var source: ObjectIdentifier
    var recipe: EditRecipe
    var includesCrop: Bool
    var overlayMaskID: UUID?
    var maskDetectionRevision: Int
    var hoveredObject: MaskEditingState.HoveredObject?
    var showsClipping: Bool
}
