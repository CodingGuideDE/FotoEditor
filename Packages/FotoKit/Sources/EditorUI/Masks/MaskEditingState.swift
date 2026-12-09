import EditModel
import Foundation
import Observation
import SwiftUI

/// UI state of the mask tool. Not part of the recipe: it is not saved and not undoable.
@MainActor
@Observable
public final class MaskEditingState {
    public var selectedMaskID: UUID?
    /// Red overlay over the selected mask's area (key `O`).
    public var isOverlayVisible = false
    /// Mask whose name is being edited in the mask list (EditorSession+MaskRename).
    public internal(set) var renamingMaskID: UUID?

    // Settings for the next brush stroke. The defaults match a medium soft brush.
    public var brushRadius: Double = 5
    public var brushFeather: Double = 50
    public var brushFlow: Double = 100
    public var isErasing = false

    /// `true` while a brush stroke is being painted.
    var isPainting = false

    /// Lasso: the next outline removes its area instead of adding it (⌥ while drawing inverts this).
    public var isLassoSubtracting = false

    // MARK: Subject detection

    public enum DetectionStatus: Equatable, Sendable {
        case idle
        case running
        case failed
    }

    /// Whether Vision is looking for subjects or people in the photo right now.
    public internal(set) var detectionStatus: DetectionStatus = .idle
    /// Bumped when a detection finishes, so the canvas renders the new masks.
    var segmentationRevision = 0
    /// Detections started but not finished; keeps the same detection from running twice.
    @ObservationIgnored var runningDetections: Set<SubjectMask.Detection> = []
    /// Detections that failed; not retried automatically (that would loop), only by the user.
    @ObservationIgnored var failedDetections: Set<SubjectMask.Detection> = []
    /// The detected object under the pointer in a subject mask (highlighted on the canvas).
    var hoveredObject: HoveredObject?

    // MARK: Object masks (clicked objects, macOS 27)

    public enum ObjectStatus: Equatable, Sendable {
        case idle
        /// The system downloads Vision's segmentation model (first use on this Mac).
        case downloadingModel
        case running
        case failed
    }

    public internal(set) var objectStatus: ObjectStatus = .idle
    /// Object clicks: the next click takes an area away instead of adding it (⌥ inverts this).
    public var isObjectExcluding = false
    /// Object masks being computed or failed; failed ones are not retried automatically.
    @ObservationIgnored var runningObjectMasks: Set<ObjectMask> = []
    @ObservationIgnored var failedObjectMasks: Set<ObjectMask> = []
    /// The photo's `ObjectSegmenter` (macOS 27; typed `AnyObject` so this class needs no availability).
    @ObservationIgnored var objectSegmenterStorage: AnyObject?

    struct HoveredObject: Equatable {
        let target: SubjectMask.Target
        let index: Int
        /// Where the pointer is; it lies on the object.
        let point: NormalizedPoint

        /// Same object, so moving the pointer within it does not re-render the canvas.
        static func == (a: HoveredObject, b: HoveredObject) -> Bool {
            a.target == b.target && a.index == b.index
        }
    }

    public init() {}

    /// Changes the brush size by one step (keys `[` and `]`), proportionally so it feels the
    /// same for small and large brushes.
    public func stepBrushRadius(larger: Bool) {
        let factor = larger ? 1.2 : 1 / 1.2
        let range = BrushMask.Stroke.radiusRange
        brushRadius = min(max(brushRadius * factor, range.lowerBound), range.upperBound)
    }

    /// Binding for controls in panels (the session exposes this object as a constant).
    func binding<Value>(_ keyPath: ReferenceWritableKeyPath<MaskEditingState, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: keyPath] }, set: { self[keyPath: keyPath] = $0 })
    }
}
