import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Foundation
import MediaIO
import os

/// Renders a recipe at full resolution and writes it in one or more formats.
///
/// The source is decoded once and the same rendered image is encoded for every format, so
/// all exports share resolution, color and edits; only the container/codec differs.
public actor ExportService {
    public struct Job: Sendable {
        public var sourceURL: URL
        public var recipe: EditRecipe
        public var settings: ExportSettings
        public var formats: [ExportFormat]
        public var directory: URL
        /// File name without extension; defaults to the source's name.
        public var baseName: String

        public init(
            sourceURL: URL, recipe: EditRecipe, settings: ExportSettings, formats: [ExportFormat], directory: URL,
            baseName: String? = nil
        ) {
            self.sourceURL = sourceURL
            self.recipe = recipe
            self.settings = settings
            self.formats = formats
            self.directory = directory
            self.baseName = baseName ?? sourceURL.deletingPathExtension().lastPathComponent
        }
    }

    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "RenderEngine")
    private static let signposter = OSSignposter(logger: logger)

    /// Separate from the preview context: no intermediate caching, so a large export doesn't
    /// keep hundreds of megabytes alive afterwards (ARCHITECTURE.md §4.2).
    private let context = CIContext(options: [
        .workingColorSpace: RenderContext.workingColorSpace,
        .workingFormat: CIFormat.RGBAh,
        .cacheIntermediates: false,
        .name: "FotoEditor.export",
    ])

    public init() {}

    /// Exports `job` and returns the written files in format order.
    /// `progress` is called with the number of finished files after each one.
    public func export(_ job: Job, progress: @Sendable (Int) -> Void = { _ in }) async throws -> [URL] {
        let state = Self.signposter.beginInterval("export")
        defer { Self.signposter.endInterval("export", state) }

        try Task.checkCancellation()
        let decoded = try ImageSourceLoader.decode(url: job.sourceURL)
        let header = try ExportSourceInfo.read(from: job.sourceURL)
        // One pipeline per job: subject masks are detected for this photo only.
        let pipeline = RenderPipeline()
        try await pipeline.prepareMasks(for: job.recipe, source: decoded.image, context: context)
        let rendered = pipeline.apply(job.recipe, to: decoded.image)
        // The output size derives from the rendered (cropped) image, not the decoded source.
        let source = ExportSourceInfo(
            pixelSize: rendered.extent.size,
            bitsPerComponent: header.bitsPerComponent,
            isRAW: decoded.isRAW,
            colorSpace: header.colorSpace ?? decoded.image.colorSpace,
            hasAlpha: header.hasAlpha)
        let metadata = ExportMetadata.properties(from: job.sourceURL, policy: job.settings.metadata)

        var written: [URL] = []
        for format in job.formats {
            try Task.checkCancellation()
            let options = ResolvedExportOptions(settings: job.settings, format: format, source: source)
            let image = Self.scaled(rendered, to: options.pixelSize)
            let destination = ExportNaming.destinationURL(in: job.directory, baseName: job.baseName, format: format)
            try ImageEncoder.write(image, context: context, options: options, metadata: metadata, to: destination)
            written.append(destination)
            progress(written.count)
        }
        return written
    }

    /// High-quality downscale (Lanczos) to exactly `size`. Returns the image unchanged at full size.
    static func scaled(_ image: CIImage, to size: CGSize) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, size != extent.size else { return image }
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        filter.scale = Float(size.height / extent.height)
        filter.aspectRatio = Float((size.width / extent.width) / (size.height / extent.height))
        guard let output = filter.outputImage else { return image }
        // Clamp-then-crop avoids a soft, semi-transparent last row/column from fractional extents.
        return output.clampedToExtent().cropped(to: CGRect(origin: .zero, size: size))
    }
}
