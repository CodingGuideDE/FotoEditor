import CoreImage
import EditModel
import Foundation
import Testing

@testable import Masking

/// Runs Vision's real segmentation model (macOS 27; the first run may download it).
@Suite(.serialized, .timeLimit(.minutes(2)))
struct ObjectSegmenterVisionTests {
    private let context = CIContext(options: [.workingColorSpace: NSNull()])

    /// A dark photo with one bright square.
    private func photo(squareAt rect: CGRect) -> CIImage {
        let size = CGRect(x: 0, y: 0, width: 400, height: 300)
        let square = CIImage(color: CIColor(red: 0.95, green: 0.9, blue: 0.2)).cropped(to: rect)
        return square.composited(over: CIImage(color: CIColor(red: 0.1, green: 0.15, blue: 0.3)).cropped(to: size))
    }

    /// The model holds one photo for the whole process and only takes a new one with a
    /// seed-only request. Opening a photo whose saved mask has several clicks right after
    /// editing another photo must still segment the opened photo.
    @available(macOS 27.0, *)
    @Test func savedMaskWithSeveralClicksUsesItsOwnPhoto() async throws {
        try await ObjectSegmenter.ensureModel()
        // Bright square on the left (Core Image y up; normalized y down).
        let previous = ObjectSegmenter(
            image: photo(squareAt: CGRect(x: 40, y: 100, width: 100, height: 100)), context: context)
        _ = try await previous.mask(for: ObjectMask(prompts: [.init(point: NormalizedPoint(x: 0.22, y: 0.5))]))

        // Opened photo: the square is on the right; the saved mask clicked it twice.
        let opened = ObjectSegmenter(
            image: photo(squareAt: CGRect(x: 260, y: 100, width: 100, height: 100)), context: context)
        let clicks = ObjectMask(prompts: [
            .init(point: NormalizedPoint(x: 0.76, y: 0.45)), .init(point: NormalizedPoint(x: 0.78, y: 0.55)),
        ])
        let mask = try await opened.mask(for: clicks)
        #expect(mask.value(ofObject: 0, at: NormalizedPoint(x: 0.77, y: 0.5)) > 0.5, "the opened photo's square")
        // On the previous photo the clicks hit the dark background, which a stale model selects.
        #expect(mask.value(ofObject: 0, at: NormalizedPoint(x: 0.5, y: 0.1)) < 0.5, "not the background")
        #expect(mask.value(ofObject: 0, at: NormalizedPoint(x: 0.22, y: 0.5)) < 0.5, "not the previous photo's square")
    }
}
