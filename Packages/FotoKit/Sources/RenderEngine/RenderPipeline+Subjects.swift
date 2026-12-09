import CoreImage
import EditModel
import Masking

extension RenderPipeline {
    /// Computes everything Vision-based masks of `recipe` need on `source` and hands it to this
    /// pipeline's mask renderer: subject/person detection and clicked objects. A pipeline renders
    /// one photo at a time: callers that render several photos use one pipeline per photo.
    ///
    /// The editor computes these asynchronously instead (EditorSession+Subjects), so the canvas
    /// stays interactive; export and thumbnails call this before rendering.
    /// Object masks need macOS 27; on older systems they render empty.
    public func prepareMasks(for recipe: EditRecipe, source: CIImage, context: CIContext) async throws {
        let missing = maskRenderer.missingDetections(for: recipe)
        if !missing.isEmpty {
            let found = try SubjectSegmenter.segment(source, detections: missing, context: context)
            maskRenderer.setSegmentation(maskRenderer.segmentation?.merging(found) ?? found)
        }
        let objects = maskRenderer.missingObjectMasks(for: recipe)
        if !objects.isEmpty, #available(macOS 27.0, *) {
            try await ObjectSegmenter.ensureModel()
            let segmenter = ObjectSegmenter(image: source, context: context)
            for object in objects {
                maskRenderer.setObjectMask(try await segmenter.mask(for: object), for: object)
            }
        }
    }
}
