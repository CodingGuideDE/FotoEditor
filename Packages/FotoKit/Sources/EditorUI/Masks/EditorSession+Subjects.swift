import CoreImage
import CoreImage.CIFilterBuiltins
import DesignSystem
import EditModel
import Foundation
import Masking
import RenderEngine
import os

/// Subject, person and background masks: running Vision for the photo and picking objects.
extension EditorSession {
    private static let subjectLogger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    /// What Vision found for `detection` in this photo, or `nil` while it has not run.
    public func detectedObjects(_ detection: SubjectMask.Detection) -> SubjectSegmentation.Objects? {
        _ = maskEditing.segmentationRevision  // observed: views update when a detection finishes
        return pipeline.maskRenderer.segmentation?.objects(for: detection)
    }

    /// Starts the detections the recipe's masks need and that have not run yet, off the main
    /// actor. Called whenever the canvas image is built, so opening a photo, adding a mask and
    /// undo all trigger it; it returns immediately when there is nothing to do.
    func prepareSegmentationIfNeeded() {
        startDetections(pipeline.maskRenderer.missingDetections(for: recipe))
    }

    /// Detects subjects in the background as soon as the mask tool opens, so "Subject" and
    /// "Background" masks appear right away instead of after Vision's few hundred milliseconds.
    /// Runs once per photo; returns at once when the detection is done or running.
    public func prewarmMaskDetection() {
        let done = pipeline.maskRenderer.segmentation?.detections ?? []
        startDetections(Set([SubjectMask.Detection.subjects]).subtracting(done))
    }

    private func startDetections(_ detections: Set<SubjectMask.Detection>) {
        guard let source else { return }
        let missing = detections.subtracting(maskEditing.runningDetections).subtracting(maskEditing.failedDetections)
        guard !missing.isEmpty else { return }
        maskEditing.runningDetections.formUnion(missing)
        let image = source.image
        let renderer = pipeline.maskRenderer
        Task { [maskEditing] in
            maskEditing.detectionStatus = .running
            let result = await Task.detached(priority: .userInitiated) {
                try SubjectSegmenter.segment(image, detections: missing, context: RenderContext.shared.ciContext)
            }.result
            maskEditing.runningDetections.subtract(missing)
            switch result {
            case .success(let segmentation):
                renderer.setSegmentation(renderer.segmentation?.merging(segmentation) ?? segmentation)
                maskEditing.detectionStatus = maskEditing.runningDetections.isEmpty ? .idle : .running
            case .failure(let error):
                Self.subjectLogger.error("Subject detection failed: \(error)")
                maskEditing.failedDetections.formUnion(missing)
                maskEditing.detectionStatus = .failed
            }
            maskEditing.segmentationRevision += 1
        }
    }

    /// Runs a failed detection again (button in the panel).
    public func retrySubjectDetection() {
        maskEditing.failedDetections = []
        maskEditing.detectionStatus = .idle
        maskEditing.segmentationRevision += 1  // re-renders, which calls prepareSegmentationIfNeeded()
    }

    // MARK: Picking

    /// Highlights the object under the pointer (`nil` when the pointer leaves the photo).
    func hoverObject(at point: NormalizedPoint?, target: SubjectMask.Target) {
        let hovered = point.flatMap { point in
            detectedObjects(target.detection)?.object(at: point).map {
                MaskEditingState.HoveredObject(target: target, index: $0, point: point)
            }
        }
        if maskEditing.hoveredObject != hovered {
            maskEditing.hoveredObject = hovered
        }
    }

    /// A click on the photo in a subject mask. Without `extending`, only the clicked object
    /// stays selected; with it (⇧-click) the object is added or, if already selected, removed.
    /// Clicks next to every object change nothing.
    public func pickObject(at point: NormalizedPoint, in id: UUID, extending: Bool, actionName: String) {
        guard let subject = subjectMask(of: id), let objects = detectedObjects(subject.target.detection),
            let picked = objects.object(at: point)
        else { return }
        var points: [NormalizedPoint]
        if !extending {
            points = [point]
        } else if objects.objects(selectedBy: subject.points).contains(picked) {
            // Remove: keep one point per other selected object.
            let remaining = objects.objects(selectedBy: subject.points).subtracting([picked])
            points =
                subject.points.isEmpty
                ? remaining.compactMap(objects.representativePoint(ofObject:))
                : subject.points.filter { objects.object(at: $0) != picked }
        } else {
            points = subject.points + [point]
        }
        setSubjectPoints(points, of: id, actionName: actionName)
    }

    /// Selects every detected object again.
    public func selectAllObjects(in id: UUID, actionName: String) {
        guard subjectMask(of: id)?.points.isEmpty == false else { return }
        setSubjectPoints([], of: id, actionName: actionName)
    }

    func subjectMask(of id: UUID) -> SubjectMask? {
        guard case .subject(let subject) = mask(id)?.components.first?.kind else { return nil }
        return subject
    }

    private func setSubjectPoints(_ points: [NormalizedPoint], of id: UUID, actionName: String) {
        changeMask(id, actionName: actionName) { mask in
            guard !mask.components.isEmpty, case .subject(var subject) = mask.components[0].kind else { return }
            subject.points = points
            mask.components[0].kind = .subject(subject)
        }
    }

    // MARK: Canvas

    /// Lightly tints the object under the pointer, so it is clear what a click would select.
    func hoveredObjectHighlight(on image: CIImage) -> CIImage {
        guard selectedTool == .masks, let hovered = maskEditing.hoveredObject,
            case .subject = selectedMask?.components.first?.kind
        else { return image }
        // The person target keeps its own detection; subject and background both show subjects.
        let target: SubjectMask.Target = hovered.target == .person ? .person : .subject
        let highlight = LocalAdjustmentMask(
            name: "", opacity: Self.hoverHighlightOpacity,
            components: [MaskComponent(kind: .subject(SubjectMask(target: target, points: [hovered.point])))])
        let maskImage = pipeline.maskImage(for: highlight, recipe: recipe, renderedExtent: image.extent)
        let tint = CIImage(color: CIColor(cgColor: .maskOverlay)).cropped(to: image.extent)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = tint.composited(over: image)
        blend.backgroundImage = image
        blend.maskImage = maskImage
        return blend.outputImage ?? image
    }

    /// Strength of the hover tint relative to the full mask overlay.
    private static let hoverHighlightOpacity = 50.0
}
