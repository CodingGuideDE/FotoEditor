import CoreImage
import CoreVideo
import EditModel
import Foundation
import Testing

@testable import Masking

struct SubjectMaskTests {
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 100)
    private let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .workingFormat: CIFormat.RGBAh,
    ])

    /// 20 × 10 raster with two objects: 0 = left half, 1 = top-right quarter.
    private static func objects() -> SubjectSegmentation.Objects {
        let width = 20
        let height = 10
        var left = Data(count: width * height)
        var topRight = Data(count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                if x < width / 2 { left[y * width + x] = 255 }
                if x >= width / 2, y < height / 2 { topRight[y * width + x] = 255 }
            }
        }
        return SubjectSegmentation.Objects(width: width, height: height, planes: [left, topRight])
    }

    private func renderer(_ detections: [SubjectMask.Detection: SubjectSegmentation.Objects]?) -> MaskRenderer {
        let renderer = MaskRenderer()
        renderer.setSegmentation(detections.map(SubjectSegmentation.init))
        return renderer
    }

    private func value(_ image: CIImage, x: Double, y: Double) -> Float {
        let px = (extent.minX + x * extent.width).rounded(.down)
        let py = (extent.maxY - y * extent.height).rounded(.down)
        var pixel = [Float](repeating: 0, count: 4)
        context.render(
            image, toBitmap: &pixel, rowBytes: 16,
            bounds: CGRect(x: px, y: min(py, extent.maxY - 1), width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return pixel[0]
    }

    private func mask(_ subject: SubjectMask, renderer: MaskRenderer) -> CIImage {
        renderer.mask(
            for: LocalAdjustmentMask(name: "Test", components: [MaskComponent(kind: .subject(subject))]), in: extent)
    }

    private static let bottomRight = NormalizedPoint(x: 0.75, y: 0.75)
    private static let topRight = NormalizedPoint(x: 0.75, y: 0.25)
    private static let left = NormalizedPoint(x: 0.25, y: 0.5)

    // MARK: Rendering

    @Test func allSubjectsCoverEveryObjectAndKeepTheirPlace() {
        let image = mask(SubjectMask(target: .subject), renderer: renderer([.subjects: Self.objects()]))
        #expect(value(image, x: 0.25, y: 0.5) > 0.99)
        #expect(value(image, x: 0.75, y: 0.25) > 0.99)  // top stays top (raster rows run top to bottom)
        #expect(value(image, x: 0.75, y: 0.75) < 0.01)
        #expect(image.extent == extent)
    }

    @Test func clickedPointSelectsOnlyThatObject() {
        let subject = SubjectMask(target: .subject, points: [Self.topRight])
        let image = mask(subject, renderer: renderer([.subjects: Self.objects()]))
        #expect(value(image, x: 0.75, y: 0.25) > 0.99)
        #expect(value(image, x: 0.25, y: 0.5) < 0.01)
    }

    @Test func clickOnNothingSelectsNothing() {
        let subject = SubjectMask(target: .subject, points: [Self.bottomRight])
        let image = mask(subject, renderer: renderer([.subjects: Self.objects()]))
        #expect(value(image, x: 0.25, y: 0.5) < 0.01)
        #expect(value(image, x: 0.75, y: 0.25) < 0.01)
    }

    @Test func backgroundIsTheInverseOfTheSubjects() {
        let image = mask(SubjectMask(target: .background), renderer: renderer([.subjects: Self.objects()]))
        #expect(value(image, x: 0.75, y: 0.75) > 0.99)
        #expect(value(image, x: 0.25, y: 0.5) < 0.01)
    }

    @Test func backgroundLeavesOutOnlyThePickedSubjects() {
        let subject = SubjectMask(target: .background, points: [Self.left])
        let image = mask(subject, renderer: renderer([.subjects: Self.objects()]))
        #expect(value(image, x: 0.25, y: 0.5) < 0.01)
        #expect(value(image, x: 0.75, y: 0.25) > 0.99)  // the other subject is background now
    }

    @Test func personUsesThePeopleDetection() {
        let renderer = renderer([.subjects: Self.objects()])
        // People were not detected yet: no effect.
        #expect(value(mask(SubjectMask(target: .person), renderer: renderer), x: 0.25, y: 0.5) < 0.01)
        renderer.setSegmentation(SubjectSegmentation([.people: Self.objects()]))
        #expect(value(mask(SubjectMask(target: .person), renderer: renderer), x: 0.25, y: 0.5) > 0.99)
    }

    @Test func withoutDetectionNothingIsSelected() {
        let renderer = renderer(nil)
        #expect(value(mask(SubjectMask(target: .subject), renderer: renderer), x: 0.25, y: 0.5) < 0.01)
        #expect(value(mask(SubjectMask(target: .background), renderer: renderer), x: 0.75, y: 0.75) < 0.01)
    }

    @Test func photoWithoutObjectsIsAllBackground() {
        let empty = SubjectSegmentation.Objects(width: 20, height: 10, planes: [])
        let renderer = renderer([.subjects: empty])
        #expect(value(mask(SubjectMask(target: .subject), renderer: renderer), x: 0.5, y: 0.5) < 0.01)
        #expect(value(mask(SubjectMask(target: .background), renderer: renderer), x: 0.5, y: 0.5) > 0.99)
    }

    @Test func subjectCombinesWithOtherComponents() {
        // Subject minus a lasso around the top-right object.
        let lasso = LassoMask(
            regions: [
                .init(points: [
                    NormalizedPoint(x: 0.5, y: 0), NormalizedPoint(x: 1, y: 0), NormalizedPoint(x: 1, y: 0.5),
                    NormalizedPoint(x: 0.5, y: 0.5),
                ])
            ], feather: 0)
        let mask = LocalAdjustmentMask(
            name: "Test",
            components: [
                MaskComponent(kind: .subject(SubjectMask(target: .subject))),
                MaskComponent(operation: .subtract, kind: .lasso(lasso)),
            ])
        let image = renderer([.subjects: Self.objects()]).mask(for: mask, in: extent)
        #expect(value(image, x: 0.25, y: 0.5) > 0.99)
        #expect(value(image, x: 0.75, y: 0.25) < 0.01)
    }

    // MARK: Picking

    @Test func objectUnderPoint() {
        let objects = Self.objects()
        #expect(objects.object(at: Self.left) == 0)
        #expect(objects.object(at: Self.topRight) == 1)
        #expect(objects.object(at: Self.bottomRight) == nil)
        #expect(objects.objects(selectedBy: []) == IndexSet([0, 1]))
        #expect(objects.objects(selectedBy: [Self.topRight, Self.bottomRight]) == IndexSet([1]))
    }

    @Test func missingDetectionsFollowTheRecipe() {
        var recipe = EditRecipe()
        recipe.masks = [
            LocalAdjustmentMask(
                name: "A", components: [MaskComponent(kind: .subject(SubjectMask(target: .background)))]),
            LocalAdjustmentMask(name: "B", components: [MaskComponent(kind: .subject(SubjectMask(target: .person)))]),
        ]
        let renderer = renderer([.subjects: Self.objects()])
        #expect(renderer.missingDetections(for: recipe) == [.people])
        #expect(MaskRenderer().missingDetections(for: EditRecipe()).isEmpty)
    }

    // MARK: Vision

    @Test func visionInputIsScaledToTheMaximumSize() throws {
        let image = CIImage(color: .gray).cropped(to: CGRect(x: 0, y: 0, width: 4000, height: 1000))
        let input = try SubjectSegmenter.visionInput(from: image, context: context)
        #expect(input.width == 2048 && input.height == 512)
        let small = CIImage(color: .gray).cropped(to: CGRect(x: 10, y: 20, width: 300, height: 200))
        let unscaled = try SubjectSegmenter.visionInput(from: small, context: context)
        #expect(unscaled.width == 300 && unscaled.height == 200)
    }

    @Test func floatMaskBufferBecomesEightBitRows() throws {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 2, 2, kCVPixelFormatType_OneComponent32Float, nil, &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        let base = try #require(CVPixelBufferGetBaseAddress(pixels))
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixels)
        let values: [[Float]] = [[0, 1], [0.5, 2]]
        for y in 0..<2 {
            let row = (base + y * bytesPerRow).assumingMemoryBound(to: Float.self)
            for x in 0..<2 { row[x] = values[y][x] }
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        let plane = try #require(SubjectSegmenter.plane(from: pixels, width: 2, height: 2))
        #expect(Array(plane) == [0, 255, 128, 255])
        #expect(SubjectSegmenter.plane(from: pixels, width: 3, height: 2) == nil)
    }

    /// Runs the real Vision requests on a synthetic photo. Whether Vision finds an object in a
    /// drawing is up to the model, so only the shape of the result is checked.
    @Test func visionRunsOnBothDetections() throws {
        let photo = CIImage(color: CIColor(red: 0.2, green: 0.5, blue: 0.9))
            .cropped(to: CGRect(x: 0, y: 0, width: 600, height: 400))
        let disc = CIFilter(
            name: "CIRadialGradient",
            parameters: [
                "inputCenter": CIVector(x: 300, y: 200), "inputRadius0": 100, "inputRadius1": 102,
                "inputColor0": CIColor(red: 0.9, green: 0.3, blue: 0.1),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
            ])!.outputImage!.cropped(to: photo.extent)
        let segmentation = try SubjectSegmenter.segment(
            disc.composited(over: photo), detections: [.subjects, .people], context: context)
        #expect(segmentation.detections == [.subjects, .people])
        let subjects = try #require(segmentation.objects(for: .subjects))
        #expect(subjects.width == 600 && subjects.height == 400)
    }
}
