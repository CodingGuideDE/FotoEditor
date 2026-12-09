import CoreImage
import EditModel
import Foundation
import Testing

@testable import MediaIO
@testable import RenderEngine

/// White balance pipette and auto white balance: the values found must make the photo neutral
/// as the pipeline renders it.
struct WhiteBalanceSolverTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    private func rgb(_ image: CIImage, x: CGFloat = 0, y: CGFloat = 0) -> SIMD3<Double> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf,
            colorSpace: space)
        return SIMD3(Double(values[0]), Double(values[1]), Double(values[2]))
    }

    private func patch(_ red: Double, _ green: Double, _ blue: Double, size: CGFloat = 40) throws -> CIImage {
        let color = try #require(CIColor(red: red, green: green, blue: blue, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: size, height: size))
    }

    private func source(_ image: CIImage) -> DecodedImage {
        DecodedImage(image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
    }

    /// Largest deviation of R and B from G, relative to G.
    private func cast(_ color: SIMD3<Double>) -> Double {
        max(abs(color.x / color.y - 1), abs(color.z / color.y - 1))
    }

    private func applying(_ result: WhiteBalanceSolver.Result, to recipe: EditRecipe = EditRecipe()) -> EditRecipe {
        var recipe = recipe
        recipe.color.temperature = result.temperature
        recipe.color.tint = result.tint
        return recipe
    }

    @Test(arguments: [
        (0.5, 0.4, 0.3),  // warm (tungsten-like)
        (0.3, 0.4, 0.55),  // cool (shade-like)
        (0.45, 0.35, 0.45),  // magenta
        (0.35, 0.45, 0.35),  // green (fluorescent-like)
    ])
    func pipetteMakesThePickedColourNeutral(red: Double, green: Double, blue: Double) async throws {
        let image = try patch(red, green, blue)
        let result = try #require(
            await WhiteBalanceSolver.picked(recipe: EditRecipe(), source: source(image), at: CGPoint(x: 20, y: 20)))
        let out = rgb(pipeline.apply(applying(result), to: image), x: 20, y: 20)
        #expect(cast(out) < 0.01, "\(result) → \(out)")
    }

    @Test func warmCastNeedsLowerTemperatureCoolCastHigher() async throws {
        let warm = try #require(WhiteBalanceSolver.neutralizing(red: 0.5, green: 0.4, blue: 0.3))
        let cool = try #require(WhiteBalanceSolver.neutralizing(red: 0.3, green: 0.4, blue: 0.55))
        #expect(warm.temperature < 0)
        #expect(cool.temperature > 0)
        let green = try #require(WhiteBalanceSolver.neutralizing(red: 0.35, green: 0.45, blue: 0.35))
        #expect(green.tint > 0, "a green cast is removed towards magenta")
    }

    @Test func greyNeedsNoChange() throws {
        let result = try #require(WhiteBalanceSolver.neutralizing(red: 0.4, green: 0.4, blue: 0.4))
        #expect(abs(result.temperature) < 0.5)
        #expect(abs(result.tint) < 0.5)
    }

    @Test func blackAndOutsideGiveNothing() async throws {
        #expect(WhiteBalanceSolver.neutralizing(red: 0, green: 0, blue: 0) == nil)
        let image = try patch(0.5, 0.4, 0.3)
        let outside = await WhiteBalanceSolver.picked(
            recipe: EditRecipe(), source: source(image), at: CGPoint(x: 100, y: 100))
        #expect(outside == nil)
    }

    /// The pipette reads the photo before white balance, so the result is the same whatever the
    /// current white balance is, and other edits after it don't change it.
    @Test func pickIgnoresCurrentWhiteBalanceAndLaterEdits() async throws {
        let image = try patch(0.5, 0.4, 0.3)
        let plain = try #require(
            await WhiteBalanceSolver.picked(recipe: EditRecipe(), source: source(image), at: CGPoint(x: 20, y: 20)))
        var edited = EditRecipe()
        edited.color.temperature = 60
        edited.color.tint = -40
        edited[.exposure] = 1
        edited[.saturation] = 50
        let again = try #require(
            await WhiteBalanceSolver.picked(recipe: edited, source: source(image), at: CGPoint(x: 20, y: 20)))
        #expect(abs(plain.temperature - again.temperature) < 0.5)
        #expect(abs(plain.tint - again.tint) < 0.5)
    }

    /// A warm photo with a small, strongly coloured object: auto removes the cast of the
    /// greys, and the object barely pulls it.
    @Test func autoRemovesCastAndIgnoresColourfulAreas() async throws {
        let background = try patch(0.5, 0.4, 0.3, size: 200)
        let object = try patch(0.05, 0.6, 0.05, size: 50)
            .transformed(by: CGAffineTransform(translationX: 20, y: 20))
        let image = object.composited(over: background)
        let result = try #require(await WhiteBalanceSolver.auto(recipe: EditRecipe(), source: source(image)))
        let out = rgb(pipeline.apply(applying(result), to: image), x: 150, y: 150)
        #expect(cast(out) < 0.05, "\(result) → \(out)")
    }

    @Test func autoSkipsEmptyCornersOfStraightenedPhoto() async throws {
        let image = try patch(0.5, 0.4, 0.3, size: 200)
        var recipe = EditRecipe()
        recipe.geometry.straighten = 20  // whole frame: transparent corners
        let result = try #require(await WhiteBalanceSolver.auto(recipe: recipe, source: source(image)))
        let out = rgb(pipeline.apply(applying(result, to: recipe), to: image), x: 100, y: 100)
        #expect(cast(out) < 0.03, "\(result) → \(out)")
    }

    @Test func autoOnBlackGivesNothing() async throws {
        let image = try patch(0, 0, 0)
        #expect(await WhiteBalanceSolver.auto(recipe: EditRecipe(), source: source(image)) == nil)
    }
}
