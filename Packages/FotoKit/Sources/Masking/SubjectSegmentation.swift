import CoreGraphics
import CoreImage
import EditModel
import Foundation

/// The objects Vision found in one photo, as soft masks (one per object).
///
/// Computed once per photo by `SubjectSegmenter` and handed to `MaskRenderer`; subject mask
/// components are then built from it without running Vision again.
public struct SubjectSegmentation: Sendable {
    /// The objects of one detection (all subjects, or all people) of the same photo.
    public struct Objects: Sendable {
        /// Raster size of the masks; the masks cover the whole photo.
        public let width: Int
        public let height: Int
        /// One 8-bit soft mask per object (255 = fully part of it), rows top to bottom.
        let planes: [Data]

        /// `planes` must each hold `width × height` bytes.
        public init(width: Int, height: Int, planes: [Data]) {
            precondition(planes.allSatisfy { $0.count == width * height }, "Mask plane has the wrong size")
            self.width = width
            self.height = height
            self.planes = planes
        }

        public var count: Int { planes.count }

        /// Mask value (0…1) of object `index` at a normalized point (top-left origin).
        public func value(ofObject index: Int, at point: NormalizedPoint) -> Double {
            guard planes.indices.contains(index), width > 0, height > 0 else { return 0 }
            let x = min(max(Int(point.x * Double(width)), 0), width - 1)
            let y = min(max(Int(point.y * Double(height)), 0), height - 1)
            return Double(planes[index][y * width + x]) / 255
        }

        /// The object under a click: the one that covers the point most, if any covers it
        /// at least half.
        public func object(at point: NormalizedPoint) -> Int? {
            let best = planes.indices.max { value(ofObject: $0, at: point) < value(ofObject: $1, at: point) }
            guard let best, value(ofObject: best, at: point) >= 0.5 else { return nil }
            return best
        }

        /// The objects a selection refers to: all of them, or those under the clicks.
        public func objects(selectedBy points: [NormalizedPoint]) -> IndexSet {
            guard !points.isEmpty else { return IndexSet(planes.indices) }
            return IndexSet(points.compactMap(object(at:)))
        }

        /// A point inside object `index`, used to keep it selected without a click on it:
        /// its center if that lies inside, otherwise its fully covered pixel closest to the center.
        public func representativePoint(ofObject index: Int) -> NormalizedPoint? {
            guard planes.indices.contains(index) else { return nil }
            let plane = planes[index]
            var sumX = 0.0
            var sumY = 0.0
            var total = 0.0
            for y in 0..<height {
                for x in 0..<width {
                    let weight = Double(plane[y * width + x])
                    sumX += weight * Double(x)
                    sumY += weight * Double(y)
                    total += weight
                }
            }
            guard total > 0 else { return nil }
            let center = (x: sumX / total, y: sumY / total)
            func normalized(_ x: Double, _ y: Double) -> NormalizedPoint {
                NormalizedPoint(x: (x + 0.5) / Double(width), y: (y + 0.5) / Double(height))
            }
            if object(at: normalized(center.x, center.y)) == index { return normalized(center.x, center.y) }
            var best: (distance: Double, x: Int, y: Int)?
            for y in 0..<height {
                for x in 0..<width where plane[y * width + x] >= 128 {
                    let distance = pow(Double(x) - center.x, 2) + pow(Double(y) - center.y, 2)
                    if distance < best?.distance ?? .infinity,
                        object(at: normalized(Double(x), Double(y))) == index
                    {
                        best = (distance, x, y)
                    }
                }
            }
            return best.map { normalized(Double($0.x), Double($0.y)) }
        }

        /// Union of the given objects' masks in raster pixels (origin 0, 0), or `nil` when
        /// `indices` is empty.
        func image(of indices: IndexSet) -> CIImage? {
            var result: CIImage?
            for index in indices where planes.indices.contains(index) {
                guard let plane = Self.image(planes[index], width: width, height: height) else { continue }
                result =
                    result.map {
                        plane.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: $0])
                    } ?? plane
            }
            return result
        }

        private static let linearGray = CGColorSpace(name: CGColorSpace.linearGray)

        /// A linear grey image of one plane. CGImage rows run top to bottom, like the plane's.
        private static func image(_ plane: Data, width: Int, height: Int) -> CIImage? {
            guard let space = linearGray, let provider = CGDataProvider(data: plane as CFData),
                let cgImage = CGImage(
                    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                    space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            else { return nil }
            return CIImage(cgImage: cgImage)
        }
    }

    private var objectsByDetection: [SubjectMask.Detection: Objects]

    public init(_ objects: [SubjectMask.Detection: Objects] = [:]) {
        objectsByDetection = objects
    }

    /// The objects of `detection`, or `nil` if that detection has not run yet.
    public func objects(for detection: SubjectMask.Detection) -> Objects? {
        objectsByDetection[detection]
    }

    public var detections: Set<SubjectMask.Detection> { Set(objectsByDetection.keys) }

    /// This segmentation plus the detections of `other` (which win on overlap).
    public func merging(_ other: SubjectSegmentation) -> SubjectSegmentation {
        SubjectSegmentation(objectsByDetection.merging(other.objectsByDetection) { _, new in new })
    }

    /// The mask of `subject` over `extent` (the whole photo in pixels): 1 = selected.
    /// `nil` when the needed detection has not run yet.
    func mask(for subject: SubjectMask, in extent: CGRect) -> CIImage? {
        guard let objects = objects(for: subject.target.detection) else { return nil }
        let indices = objects.objects(selectedBy: subject.points)
        let selected: CIImage =
            objects.image(of: indices).map { image in
                image.transformed(
                    by: CGAffineTransform(
                        scaleX: extent.width / CGFloat(objects.width), y: extent.height / CGFloat(objects.height)
                    ).concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY)))
            } ?? MaskRenderer.solid(0, in: extent)
        let mask = subject.target == .background ? MaskRenderer.inverted(selected) : selected
        return mask.cropped(to: extent)
    }
}
