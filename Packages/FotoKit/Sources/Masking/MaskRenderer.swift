import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Foundation
import Synchronization

/// Turns a mask description into a greyscale Core Image mask: 1 = full effect, 0 = none.
///
/// Building the mask is cheap (a Core Image graph); only brush strokes are rasterized on the
/// CPU, and those are cached per stroke, so dragging a slider never re-rasterizes a brush.
/// Thread-safe: may be used from any thread.
public struct MaskRenderer: Sendable {
    private let brushRasterizer: BrushRasterizer
    private let lassoRasterizer: LassoRasterizer
    private let segmentationStore: SegmentationStore
    private let objectStore: ObjectMaskStore

    public init(brushCacheCapacity: Int = 256, lassoCacheCapacity: Int = 32) {
        brushRasterizer = BrushRasterizer(capacity: brushCacheCapacity)
        lassoRasterizer = LassoRasterizer(capacity: lassoCacheCapacity)
        segmentationStore = SegmentationStore()
        objectStore = ObjectMaskStore()
    }

    // MARK: Subject detection

    /// Objects found in the photo this renderer draws masks for. Subject components render
    /// empty until it is set (`SubjectSegmenter` runs asynchronously).
    public var segmentation: SubjectSegmentation? {
        segmentationStore.value.withLock { $0 }
    }

    public func setSegmentation(_ segmentation: SubjectSegmentation?) {
        segmentationStore.value.withLock { $0 = segmentation }
    }

    // MARK: Object masks

    /// The computed mask of `object`, if Vision has run for exactly these clicks.
    /// The feather doesn't matter: results are stored by `ObjectMask.detection`.
    public func objectMaskResult(for object: ObjectMask) -> SubjectSegmentation.Objects? {
        objectStore.state.withLock { $0.results[object.detection] }
    }

    /// Stores Vision's result for `object` (one plane covering the photo).
    public func setObjectMask(_ result: SubjectSegmentation.Objects, for object: ObjectMask) {
        let object = object.detection
        objectStore.state.withLock { state in
            state.results[object] = result
            state.order.removeAll { $0 == object }
            state.order.append(object)
            if let seed = object.seed { state.latestBySeed[seed.point] = result }
            while state.order.count > ObjectMaskStore.capacity {
                state.results[state.order.removeFirst()] = nil
            }
        }
    }

    /// Object masks of `recipe` whose exact clicks have not been computed yet, as
    /// `ObjectMask.detection`: changing only the feather never makes a mask missing.
    public func missingObjectMasks(for recipe: EditRecipe) -> [ObjectMask] {
        let masks = recipe.objectMasks
        return objectStore.state.withLock { state in masks.filter { state.results[$0] == nil } }
    }

    /// The exact result, or, while a refinement is still being computed, the latest result
    /// started from the same click, so the mask does not flicker on every click.
    /// The feather blurs the computed mask on the GPU (like the lasso), so changing it never runs
    /// Vision again.
    func objectMask(_ object: ObjectMask, in extent: CGRect) -> CIImage {
        guard let seed = object.seed,
            let result = objectStore.state.withLock({ $0.results[object.detection] ?? $0.latestBySeed[seed.point] }),
            let image = result.image(of: IndexSet(result.planes.indices))
        else { return Self.solid(0, in: extent) }
        let scaled = image.transformed(
            by: CGAffineTransform(
                scaleX: extent.width / CGFloat(result.width), y: extent.height / CGFloat(result.height)
            )
            .concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY))
        )
        let sigma = Self.objectFeatherSigma(feather: object.feather, longEdge: max(extent.width, extent.height))
        guard sigma >= 0.5 else { return scaled.cropped(to: extent) }
        let blur = CIFilter.gaussianBlur()
        // Clamped: an object touching the photo's border stays fully selected up to the border.
        blur.inputImage = scaled.cropped(to: extent).clampedToExtent()
        blur.radius = Float(sigma)
        return (blur.outputImage ?? scaled).cropped(to: extent)
    }

    /// Blur radius (sigma) of an object mask's feather. Relative to the photo's long edge, so the
    /// preview and the full-size export look the same; feather 100 matches the lasso's softest edge.
    static func objectFeatherSigma(feather: Double, longEdge: CGFloat) -> CGFloat {
        let range = ObjectMask.featherRange
        let f = CGFloat(min(max(feather, range.lowerBound), range.upperBound) / range.upperBound)
        return f * LassoRasterizer.maximumFeatherFraction * longEdge
    }

    /// Detections `recipe` needs that have not been run for this photo yet.
    public func missingDetections(for recipe: EditRecipe) -> Set<SubjectMask.Detection> {
        recipe.requiredDetections.subtracting(segmentation?.detections ?? [])
    }

    /// The complete mask (components combined, inverted, scaled by opacity) over `extent`,
    /// which is the pixel extent of the full image the normalized coordinates refer to.
    public func mask(for mask: LocalAdjustmentMask, in extent: CGRect) -> CIImage {
        var result = combinedComponents(mask.components, in: extent)
        if mask.isInverted {
            result = Self.inverted(result)
        }
        if mask.opacity < LocalAdjustmentMask.opacityRange.upperBound {
            result = Self.scaled(result, by: max(mask.opacity, 0) / LocalAdjustmentMask.opacityRange.upperBound)
        }
        return result.cropped(to: extent)
    }

    /// One component on its own (no operation applied), e.g. for previews.
    public func component(_ kind: MaskComponent.Kind, in extent: CGRect) -> CIImage {
        switch kind {
        case .linearGradient(let gradient): Self.linear(gradient, in: extent)
        case .radialGradient(let gradient): Self.radial(gradient, in: extent)
        case .brush(let brush): brushRasterizer.mask(for: brush, in: extent)
        case .lasso(let lasso): lassoRasterizer.mask(for: lasso, in: extent)
        // Not detected yet: no effect rather than a guess (the editor re-renders once it is).
        case .subject(let subject): segmentation?.mask(for: subject, in: extent) ?? Self.solid(0, in: extent)
        case .object(let object): objectMask(object, in: extent)
        }
    }

    // MARK: Combination

    private func combinedComponents(_ components: [MaskComponent], in extent: CGRect) -> CIImage {
        guard let first = components.first else { return Self.solid(0, in: extent) }
        var result = component(first.kind, in: extent).cropped(to: extent)
        for next in components.dropFirst() {
            let image = component(next.kind, in: extent).cropped(to: extent)
            switch next.operation {
            case .add:
                result = image.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: result])
            case .intersect:
                result = image.applyingFilter("CIMinimumCompositing", parameters: [kCIInputBackgroundImageKey: result])
            case .subtract:
                result = Self.multiply(result, Self.inverted(image))
            }
        }
        return result
    }

    // MARK: Gradients

    /// Normalized (top-left origin) → Core Image pixel coordinates (bottom-left origin).
    static func pixelPoint(_ point: NormalizedPoint, in extent: CGRect) -> CGPoint {
        CGPoint(x: extent.minX + point.x * extent.width, y: extent.maxY - point.y * extent.height)
    }

    static func linear(_ gradient: LinearGradientMask, in extent: CGRect) -> CIImage {
        let start = pixelPoint(gradient.start, in: extent)
        var end = pixelPoint(gradient.end, in: extent)
        // Coincident handles would make the direction undefined; fall back to a hard edge.
        if hypot(end.x - start.x, end.y - start.y) < 0.5 {
            end = CGPoint(x: start.x, y: start.y - 0.5)
        }
        let filter = CIFilter.smoothLinearGradient()  // smoothstep falloff
        filter.point0 = start
        filter.point1 = end
        filter.color0 = .white
        filter.color1 = .black
        return (filter.outputImage ?? solid(0, in: extent)).cropped(to: extent)
    }

    static func radial(_ gradient: RadialGradientMask, in extent: CGRect) -> CIImage {
        let radiusX = max(gradient.radiusX * extent.width, 0.5)
        let radiusY = max(gradient.radiusY * extent.height, 0.5)
        let feather = min(max(gradient.feather, 0), 100) / 100
        let inner = radiusX * (1 - feather)
        let filter = CIFilter.radialGradient()
        filter.center = .zero
        filter.radius0 = Float(inner)
        filter.radius1 = Float(max(radiusX, inner + 0.5))
        filter.color0 = .white
        filter.color1 = .black
        guard let linearFalloff = filter.outputImage else { return solid(0, in: extent) }

        // CIRadialGradient falls off linearly; smoothstep (3t² − 2t³) matches the linear
        // gradient's softness and avoids a visible edge where the falloff starts.
        let smooth = linearFalloff.applyingFilter(
            "CIColorPolynomial",
            parameters: [
                "inputRedCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2),
                "inputGreenCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2),
                "inputBlueCoefficients": CIVector(x: 0, y: 0, z: 3, w: -2),
                "inputAlphaCoefficients": CIVector(x: 1, y: 0, z: 0, w: 0),
            ])
        // Circle of radius X → ellipse → rotate (clockwise on screen = negative in Core Image's
        // y-up space) → move to the center.
        let center = pixelPoint(gradient.center, in: extent)
        let transform = CGAffineTransform(scaleX: 1, y: radiusY / radiusX)
            .concatenating(CGAffineTransform(rotationAngle: -gradient.rotationDegrees * .pi / 180))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
        return smooth.transformed(by: transform).cropped(to: extent)
    }

    // MARK: Helpers

    static func solid(_ value: Double, in extent: CGRect) -> CIImage {
        CIImage(color: CIColor(red: value, green: value, blue: value)).cropped(to: extent)
    }

    static func inverted(_ image: CIImage) -> CIImage {
        image.applyingFilter("CIColorInvert")
    }

    static func multiply(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }

    static func scaled(_ image: CIImage, by factor: Double) -> CIImage {
        let filter = CIFilter.colorMatrix()
        filter.inputImage = image
        filter.rVector = CIVector(x: factor, y: 0, z: 0, w: 0)
        filter.gVector = CIVector(x: 0, y: factor, z: 0, w: 0)
        filter.bVector = CIVector(x: 0, y: 0, z: factor, w: 0)
        return filter.outputImage ?? image
    }
}

/// Holds the current segmentation; shared by all copies of a `MaskRenderer`.
private final class SegmentationStore: Sendable {
    let value = Mutex<SubjectSegmentation?>(nil)
}

/// Computed object masks of the photo, by their exact clicks, plus the latest per first click.
private final class ObjectMaskStore: Sendable {
    /// Enough for every refinement step of several masks; a mask is a few megabytes at most.
    static let capacity = 24

    struct State {
        var results: [ObjectMask: SubjectSegmentation.Objects] = [:]
        var order: [ObjectMask] = []
        var latestBySeed: [NormalizedPoint: SubjectSegmentation.Objects] = [:]
    }

    let state = Mutex(State())
}
