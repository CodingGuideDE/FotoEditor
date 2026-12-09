import CoreImage
import EditModel
import Foundation
import Masking
import RenderEngine
import os

/// Object masks: any object picked by a click and refined with more clicks (Vision's iterative
/// segmentation, macOS 27).
extension EditorSession {
    private static let objectLogger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    /// Whether this Mac can compute object masks at all.
    public static var supportsObjectMasks: Bool {
        if #available(macOS 27.0, *) { true } else { false }
    }

    /// Computes the object masks whose clicks changed, off the main actor. Called whenever the
    /// canvas image is built (like `prepareSegmentationIfNeeded()`); returns at once when there is
    /// nothing to do. The first time, the system downloads Vision's model.
    func prepareObjectMasksIfNeeded() {
        guard #available(macOS 27.0, *), let source else { return }
        let missing = pipeline.maskRenderer.missingObjectMasks(for: recipe).filter {
            !maskEditing.runningObjectMasks.contains($0) && !maskEditing.failedObjectMasks.contains($0)
        }
        guard !missing.isEmpty else { return }
        maskEditing.runningObjectMasks.formUnion(missing)
        let segmenter = objectSegmenter(for: source.image)
        let renderer = pipeline.maskRenderer
        Task { [maskEditing] in
            do {
                if !ObjectSegmenter.isModelEnsured {
                    maskEditing.objectStatus = .downloadingModel
                    try await ObjectSegmenter.ensureModel()
                }
            } catch {
                Self.objectLogger.error("Object mask model unavailable: \(error)")
                maskEditing.runningObjectMasks.subtract(missing)
                maskEditing.failedObjectMasks.formUnion(missing)
                maskEditing.objectStatus = .failed
                maskEditing.segmentationRevision += 1
                return
            }
            maskEditing.objectStatus = .running
            // Each mask on its own: one that fails must not take the photo's other masks with it.
            var anyFailed = false
            for object in missing {
                do {
                    renderer.setObjectMask(try await segmenter.mask(for: object), for: object)
                } catch {
                    Self.objectLogger.error("Object mask failed: \(error)")
                    maskEditing.failedObjectMasks.insert(object)
                    anyFailed = true
                }
                maskEditing.runningObjectMasks.remove(object)
                maskEditing.segmentationRevision += 1
            }
            if anyFailed {
                maskEditing.objectStatus = .failed
            } else {
                maskEditing.objectStatus = maskEditing.runningObjectMasks.isEmpty ? .idle : .running
            }
        }
    }

    @available(macOS 27.0, *)
    private func objectSegmenter(for image: CIImage) -> ObjectSegmenter {
        if let segmenter = maskEditing.objectSegmenterStorage as? ObjectSegmenter { return segmenter }
        let segmenter = ObjectSegmenter(image: image, context: RenderContext.shared.ciContext)
        maskEditing.objectSegmenterStorage = segmenter
        return segmenter
    }

    /// Runs failed object masks again (button in the panel).
    public func retryObjectMasks() {
        maskEditing.failedObjectMasks = []
        maskEditing.objectStatus = .idle
        maskEditing.segmentationRevision += 1  // re-renders, which calls prepareObjectMasksIfNeeded()
    }

    /// Whether the mask of `object` for exactly its current clicks is computed.
    public func isObjectMaskReady(_ object: ObjectMask) -> Bool {
        _ = maskEditing.segmentationRevision  // observed: views update when a mask is computed
        return pipeline.maskRenderer.objectMaskResult(for: object) != nil
    }

    // MARK: Clicks

    func objectMask(of id: UUID) -> ObjectMask? {
        guard case .object(let object) = mask(id)?.components.first?.kind else { return nil }
        return object
    }

    /// A click on the photo in an object mask. The first click picks the object; later clicks
    /// add the area under them (`excluding == false`) or take it away. One undo step each.
    public func addObjectClick(at point: NormalizedPoint, to id: UUID, excluding: Bool, actionName: String) {
        guard let object = objectMask(of: id), object.canAddPrompt else { return }
        // Without an object yet, a click can only start one.
        let prompt = ObjectMask.Prompt(point: point, isExcluded: object.seed != nil && excluding)
        setObjectPrompts(object.prompts + [prompt], of: id, actionName: actionName)
    }

    /// Removes one click (clicking its marker on the photo).
    public func removeObjectClick(at index: Int, of id: UUID, actionName: String) {
        guard var prompts = objectMask(of: id)?.prompts, prompts.indices.contains(index) else { return }
        prompts.remove(at: index)
        setObjectPrompts(prompts, of: id, actionName: actionName)
    }

    /// Starts over: removes all clicks of the mask.
    public func clearObjectClicks(of id: UUID, actionName: String) {
        guard objectMask(of: id)?.prompts.isEmpty == false else { return }
        setObjectPrompts([], of: id, actionName: actionName)
    }

    private func setObjectPrompts(_ prompts: [ObjectMask.Prompt], of id: UUID, actionName: String) {
        changeMask(id, actionName: actionName) { mask in
            guard !mask.components.isEmpty, case .object(var object) = mask.components[0].kind else { return }
            object.prompts = prompts
            mask.components[0].kind = .object(object)
        }
    }
}
