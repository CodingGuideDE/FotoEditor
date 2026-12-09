import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

@MainActor
struct WhiteBalanceSessionTests {
    private func makeSession(asShot: Double? = nil) throws -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let color = try #require(CIColor(red: 0.5, green: 0.4, blue: 0.3, alpha: 1, colorSpace: space))
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 60, height: 40))
        session.source = DecodedImage(
            image: image, isRAW: asShot != nil, originalPixelSize: image.extent.size, contentType: .jpeg,
            asShotTemperature: asShot)
        return session
    }

    @Test func jpegOffersOnlyAsShotAndAuto() throws {
        let session = try makeSession()
        #expect(session.whiteBalancePresets == [.asShot, .auto])
        #expect(session.temperatureText(30) == nil)
        #expect(session.currentWhiteBalancePreset == .asShot)
    }

    @Test func rawShowsKelvinAndAppliesLightSources() async throws {
        let session = try makeSession(asShot: 5000)
        #expect(session.whiteBalancePresets == WhiteBalancePreset.allCases)
        #expect(session.temperatureText(0) == "5000 K")
        await session.applyWhiteBalancePreset(.tungsten, actionName: "WB")
        #expect(session.recipe.color.temperature < 0)
        #expect(session.recipe.color.tint == 0)
        #expect(session.currentWhiteBalancePreset == .tungsten)
        #expect(session.temperatureText(session.recipe.color.temperature) == "2850 K")

        session.setValue(session.recipe.color.temperature + 10, for: .temperature)
        #expect(session.currentWhiteBalancePreset == nil)

        await session.applyWhiteBalancePreset(.asShot, actionName: "WB")
        #expect(session.recipe.color.isWhiteBalanceNeutral)
    }

    @Test func autoIsRememberedUntilChanged() async throws {
        let session = try makeSession()
        await session.applyWhiteBalancePreset(.auto, actionName: "WB")
        #expect(session.recipe.color.temperature < 0, "warm photo is cooled")
        #expect(session.currentWhiteBalancePreset == .auto)
        session.setValue(5, for: .tint)
        #expect(session.currentWhiteBalancePreset == nil)
    }

    @Test func pipetteSetsWhiteBalanceAndEnds() async throws {
        let session = try makeSession()
        session.selectedTool = .color
        session.isPickingWhiteBalance = true
        #expect(session.isPickingFromCanvas)
        await session.pickWhiteBalance(at: CGPoint(x: 30, y: 20), actionName: "WB")
        #expect(!session.isPickingWhiteBalance)
        #expect(session.recipe.color.temperature < 0)
    }

    @Test func onlyOnePipetteAtATimeAndToolChangeEndsIt() throws {
        let session = try makeSession()
        session.selectedTool = .color
        session.isPickingWhiteBalance = true
        session.isPickingHSLColor = true
        #expect(!session.isPickingWhiteBalance)
        session.isPickingWhiteBalance = true
        #expect(!session.isPickingHSLColor)
        session.selectedTool = .light
        #expect(!session.isPickingFromCanvas)
    }
}
