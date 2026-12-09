import CoreGraphics
import CoreImage
import EditModel
import Foundation
import Synchronization
import Vision
import os

/// Finds any object the user clicks, and refines it with further clicks, using Vision's
/// iterative segmentation (macOS 27). One instance per photo: it keeps the scaled photo and the
/// Vision request handler, so refining a mask does not prepare the photo again.
@available(macOS 27.0, *)
public actor ObjectSegmenter {
    public enum Error: Swift.Error {
        case noSeed
        case cannotReadMask
    }

    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Masking")
    private static let signposter = OSSignposter(logger: logger)

    private let source: CIImage
    private let context: CIContext
    /// Identifies this photo to `ModelGate` (an object identifier could be reused after release).
    private let photoID = UUID()
    private var input: CGImage?
    private var handler: ImageRequestHandler?

    /// `image` is the oriented photo at any size; it is scaled like `SubjectSegmenter`'s input.
    public init(image: CIImage, context: CIContext) {
        source = image
        self.context = context
    }

    // MARK: Model

    private static let gate = ModelGate()

    /// Set once the model was confirmed on this Mac in this process.
    private static let modelEnsured = Mutex(false)

    /// Whether `ensureModel()` already succeeded in this process (no download can be pending).
    public static var isModelEnsured: Bool { modelEnsured.withLock { $0 } }

    /// Makes sure the system's segmentation model is on this Mac, downloading it on first use
    /// (about 20 s). Returns at once (milliseconds) when it is already there.
    ///
    /// `assetStatus` is not used to decide this: on macOS 27.2 it still reports `notReady`
    /// after a successful download, while `downloadAssets()` returns immediately once the
    /// model is present.
    public static func ensureModel() async throws {
        guard !isModelEnsured else { return }
        try await GenerateIterativeSegmentationRequest(seedPoint: Vision.NormalizedPoint(x: 0.5, y: 0.5))
            .downloadAssets()
        modelEnsured.withLock { $0 = true }
    }

    // MARK: Segmentation

    /// The mask of `object` as one 8-bit plane covering the photo (empty if Vision finds
    /// nothing at the clicks).
    public func mask(for object: ObjectMask) async throws -> SubjectSegmentation.Objects {
        guard let seed = object.seed else { throw Error.noSeed }
        let state = Self.signposter.beginInterval("objectMask")
        defer { Self.signposter.endInterval("objectMask", state) }

        let (input, handler) = try prepared()
        // One request at a time in the whole process, see `ModelGate`.
        await Self.gate.acquire()
        let outcome: Result<SubjectSegmentation.Objects, any Swift.Error>
        do {
            if await Self.gate.photo != photoID, !object.refinements.isEmpty {
                // Hands this photo to the model; only a seed-only request does that.
                let handOver = GenerateIterativeSegmentationRequest(seedPoint: Self.visionPoint(seed.point))
                handOver.qualityLevel = .accurate
                _ = try await handler.perform(handOver)
            }
            await Self.gate.setPhoto(photoID)
            outcome = .success(try await segment(object, seed: seed, input: input, handler: handler))
        } catch {
            await Self.gate.setPhoto(nil)  // unknown what the model holds now
            outcome = .failure(error)
        }
        await Self.gate.release()
        return try outcome.get()
    }

    private func segment(
        _ object: ObjectMask, seed: ObjectMask.Prompt, input: CGImage, handler: ImageRequestHandler
    ) async throws -> SubjectSegmentation.Objects {
        let request = GenerateIterativeSegmentationRequest(seedPoint: Self.visionPoint(seed.point))
        request.qualityLevel = .accurate
        for prompt in object.refinements {
            if prompt.isExcluded {
                try request.addExcludedPoint(Self.visionPoint(prompt.point))
            } else {
                try request.addIncludedPoint(Self.visionPoint(prompt.point))
            }
        }
        let width = input.width
        let height = input.height
        guard let observation = try await handler.perform(request) else {
            return SubjectSegmentation.Objects(width: width, height: height, planes: [Data(count: width * height)])
        }
        guard let plane = Self.plane(from: try observation.cgImage, width: width, height: height) else {
            throw Error.cannotReadMask
        }
        return SubjectSegmentation.Objects(width: width, height: height, planes: [plane])
    }

    private func prepared() throws -> (CGImage, ImageRequestHandler) {
        if let input, let handler { return (input, handler) }
        let input = try SubjectSegmenter.visionInput(from: source, context: context)
        let handler = ImageRequestHandler(input)
        self.input = input
        self.handler = handler
        return (input, handler)
    }

    /// Vision's normalized points have a bottom-left origin; the recipe's a top-left one.
    static func visionPoint(_ point: EditModel.NormalizedPoint) -> Vision.NormalizedPoint {
        Vision.NormalizedPoint(x: point.x, y: 1 - point.y)
    }

    /// Draws Vision's mask (any size and grey format) into an 8-bit plane of `width × height`,
    /// rows top to bottom. Monochrome masks are drawn in their own color space, so their values
    /// are copied without a gamma conversion.
    static func plane(from mask: CGImage, width: Int, height: Int) -> Data? {
        let space =
            mask.colorSpace.flatMap { $0.model == .monochrome ? $0 : nil }
            ?? CGColorSpace(name: CGColorSpace.linearGray)
        guard let space else { return nil }
        var plane = Data(count: width * height)
        let drawn = plane.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) -> Bool in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: space, bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.interpolationQuality = .high
            context.draw(mask, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? plane : nil
    }
}

/// Vision's iterative segmentation model is shared by the whole process and holds one photo.
/// It only takes a new photo with a request that has nothing but a seed point; a request with
/// more points silently runs on whatever photo the model held before, e.g. the previously
/// edited one (measured on macOS 27.2: masks with correct clicks but nonsensical areas when a
/// saved photo is opened), or fails with "Must setImage before getMask" in a fresh process.
///
/// The gate runs one request at a time across all `ObjectSegmenter`s (editor, export,
/// thumbnails) and remembers whose photo the model holds, so a segmenter hands its photo over
/// first when needed and no other request can slip in between.
@available(macOS 27.0, *)
private actor ModelGate {
    private var isBusy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// The segmenter whose photo the model holds, `nil` if unknown.
    private(set) var photo: UUID?

    func acquire() async {
        guard isBusy else {
            isBusy = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            isBusy = false
        } else {
            waiters.removeFirst().resume()  // stays busy, handed over
        }
    }

    func setPhoto(_ photo: UUID?) {
        self.photo = photo
    }
}
