import CoreImage
import EditModel
import Foundation
import RenderEngine
import Testing

@testable import EditorUI
@testable import MediaIO

@MainActor
struct PresetSessionTests {
    private let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        return manager
    }()

    private func makeSession(size: CGSize = CGSize(width: 300, height: 200)) -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.3, blue: 0.2)).cropped(
            to: CGRect(origin: .zero, size: size))
        session.source = DecodedImage(image: image, isRAW: false, originalPixelSize: size, contentType: .jpeg)
        session.undoManager = undoManager
        return session
    }

    private func step(_ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    private func preset(_ id: String) throws -> Preset {
        try #require(BuiltInPresets.preset(id: id))
    }

    @Test func applyingIsOneUndoStep() throws {
        let session = makeSession()
        session.setValue(0.5, for: .exposure)
        let before = session.recipe
        step { session.applyPreset(try! preset("film.cinematic"), actionName: "Apply") }

        #expect(session.appliedPresetID == "film.cinematic")
        #expect(session.intactPreset?.intensity == 100)
        #expect(session.isModified(.presets))
        #expect(session.value(of: .exposure) == 0.5)

        undoManager.undo()
        #expect(session.recipe == before)
        #expect(!session.isModified(.presets))
    }

    @Test func intensityDragIsAdjustableAndUndoable() throws {
        let session = makeSession()
        step { session.applyPreset(try! preset("natural.vivid"), actionName: "Apply") }
        let full = session.recipe

        step {
            session.beginInteraction()
            session.setPresetIntensity(40)
            session.setPresetIntensity(20)
            session.endInteraction(actionName: "Change Intensity")
        }
        #expect(session.intactPreset?.intensity == 20)
        #expect(abs(session.value(of: .vibrance) - 8) < 1e-9)  // 20 % of 40

        undoManager.undo()
        #expect(session.recipe == full)
    }

    @Test func switchingKeepsTheIntensity() throws {
        let session = makeSession()
        step { session.applyPreset(try! preset("warm.summer"), actionName: "Apply") }
        session.setPresetIntensity(60)
        step { session.applyPreset(try! preset("cool.winter"), actionName: "Apply") }
        #expect(session.intactPreset?.preset.id == "cool.winter")
        #expect(session.intactPreset?.intensity == 60)
    }

    @Test func editingAfterwardsEndsTheIntensitySlider() throws {
        let session = makeSession()
        step { session.applyPreset(try! preset("natural.clear"), actionName: "Apply") }
        session.setValue(60, for: .contrast)
        #expect(session.intactPreset == nil)
        #expect(session.appliedPresetID == "natural.clear")
        session.setPresetIntensity(10)  // no effect any more
        #expect(session.value(of: .contrast) == 60)
    }

    @Test func removingRestoresTheEdit() throws {
        let session = makeSession()
        session.setValue(-20, for: .temperature)
        let before = session.recipe
        step { session.applyPreset(try! preset("warm.goldenHour"), actionName: "Apply") }
        step { session.removePreset(actionName: "Remove") }
        #expect(session.recipe == before)
    }

    /// ARCHITECTURE.md §8: 30 preset thumbnails ≤ 500 ms (24 MP preview source).
    @Test func thumbnailsMeetTheBudget() async throws {
        await KernelLibrary.warmUp()
        let session = makeSession(size: CGSize(width: 3072, height: 2048))
        let source = try #require(session.source)
        let thumbnails = PresetThumbnails()
        // First run: downscales the source once and warms up Core Image.
        await thumbnails.update(source: source, base: EditRecipe(), presets: BuiltInPresets.all)
        #expect(thumbnails.images.count == BuiltInPresets.all.count)

        var base = EditRecipe()
        base[.exposure] = 0.3
        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            await thumbnails.update(source: source, base: base, presets: BuiltInPresets.all)
        }
        let perThirty = elapsed / BuiltInPresets.all.count * 30
        #expect(perThirty < .milliseconds(500), "30 thumbnails took \(perThirty)")
    }
}
