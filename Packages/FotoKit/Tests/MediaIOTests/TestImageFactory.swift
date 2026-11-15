import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Writes small synthetic images to a temporary directory. Removes everything on `deinit`.
final class TestImageFactory {
    let directory: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MediaIOTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Whether ImageIO on this system can write `type` (WebP, JPEG XL … are read-only).
    static func canWrite(_ type: UTType) -> Bool {
        (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).contains(type.identifier)
    }

    func makeCGImage(width: Int, height: Int, bitsPerComponent: Int = 8, alpha: Bool = false) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let alphaInfo: CGImageAlphaInfo = alpha ? .premultipliedLast : .noneSkipLast
        var bitmapInfo = alphaInfo.rawValue
        if bitsPerComponent == 16 {
            bitmapInfo |= CGBitmapInfo.byteOrder16Little.rawValue
        }
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: bitsPerComponent, bytesPerRow: 0,
                space: space, bitmapInfo: bitmapInfo))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: alpha ? 0.5 : 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }

    /// Writes one or more images into a single file. `primaryIndex` marks the primary image
    /// (HEIC only). `fileName` overrides the default "<uuid>.<preferred extension>".
    @discardableResult
    func write(
        _ images: [CGImage], type: UTType, fileName: String? = nil, properties: [CFString: Any] = [:],
        primaryIndex: Int? = nil, subfolder: String? = nil
    ) throws -> URL {
        var folder = directory
        if let subfolder {
            folder = directory.appendingPathComponent(subfolder, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let name = fileName ?? "\(UUID().uuidString).\(type.preferredFilenameExtension ?? "img")"
        let url = folder.appendingPathComponent(name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil))
        for (index, image) in images.enumerated() {
            var imageProperties = properties
            if index == primaryIndex {
                // Must be set per image; a container-level index is ignored by the HEIC writer.
                imageProperties[kCGImagePropertyPrimaryImage] = true
            }
            CGImageDestinationAddImage(destination, image, imageProperties as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(destination))
        return url
    }

    @discardableResult
    func writeImage(
        width: Int = 40, height: Int = 20, type: UTType, fileName: String? = nil, orientation: Int = 1,
        subfolder: String? = nil
    ) throws -> URL {
        try write(
            [makeCGImage(width: width, height: height)], type: type, fileName: fileName,
            properties: [kCGImagePropertyOrientation: orientation], subfolder: subfolder)
    }

    @discardableResult
    func writeFile(_ name: String, contents: String = "not an image", subfolder: String? = nil) throws -> URL {
        var folder = directory
        if let subfolder {
            folder = directory.appendingPathComponent(subfolder, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let url = folder.appendingPathComponent(name)
        try Data(contents.utf8).write(to: url)
        return url
    }
}
