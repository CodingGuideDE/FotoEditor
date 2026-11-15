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

    public private(set) var recipe = EditRecipe()
    public var selectedTool: EditorTool = .light
    public var isShowingOriginal = false

    public private(set) var isLoading = true
    public private(set) var loadError: String?
    public private(set) var source: DecodedImage?

    /// Set by the editor view from the window's environment.
    @ObservationIgnored public var undoManager: UndoManager?

    @ObservationIgnored private var recipeBeforeInteraction: EditRecipe?
    @ObservationIgnored private let access: SecurityScopedAccess
    @ObservationIgnored private let renderService: RenderService
    @ObservationIgnored private let pipeline = RenderPipeline()
    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    /// TODO(M1): derive from canvas size × backing scale and zoom level.
    private static let previewMaxPixelSize: CGFloat = 3072

    public init(url: URL, renderService: RenderService = RenderService()) {
        self.url = url
        self.access = SecurityScopedAccess(url: url)
        self.renderService = renderService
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

    /// Core Image graph for the canvas. Cheap to build; evaluated by the canvas on draw.
    public var displayImage: CIImage? {
        guard let source else { return nil }
        return isShowingOriginal ? source.image : pipeline.apply(recipe, to: source.image)
    }

    // MARK: Editing intents

    public func value(of parameter: ParameterID) -> Double {
        recipe[parameter]
    }

    /// Live update, e.g. while dragging. Undo is recorded by `endInteraction()`.
    public func setValue(_ value: Double, for parameter: ParameterID) {
        isShowingOriginal = false
        recipe[parameter] = value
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

    public func reset(_ group: AdjustmentGroup, actionName: String) {
        let before = recipe
        recipe.reset(group)
        registerUndo(restoring: before, actionName: actionName)
    }

    public func resetAll(actionName: String) {
        let before = recipe
        recipe = EditRecipe()
        registerUndo(restoring: before, actionName: actionName)
    }

    public func isModified(_ tool: EditorTool) -> Bool {
        guard let group = tool.adjustmentGroup else { return false }
        return !recipe.isNeutral(group)
    }

    // MARK: Undo

    private func registerUndo(restoring previous: EditRecipe, actionName: String) {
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
