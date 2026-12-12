import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

@MainActor
struct OrientationSessionTests {
    private func makeSession() -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        return session
    }

    @Test func rotatingTurnsTheCanvasImageAndIsUndoable() throws {
        let session = makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        undoManager.beginUndoGrouping()
        session.rotate(clockwise: true)
        undoManager.endUndoGrouping()
        #expect(session.recipe.geometry.quarterTurns == 1)
        #expect(session.displayImage?.extent.size == CGSize(width: 200, height: 300))
        #expect(session.cropImageSize == CGSize(width: 200, height: 300))
        undoManager.undo()
        #expect(session.recipe.geometry.quarterTurns == 0)
        #expect(session.displayImage?.extent.size == CGSize(width: 300, height: 200))
    }

    @Test func flipsAndPerspective() {
        let session = makeSession()
        session.flipHorizontally()
        #expect(session.recipe.geometry.flipHorizontal)
        session.setPerspective(vertical: 250)
        #expect(session.perspectiveVertical == 100)  // clamped to the range
        session.setPerspective(horizontal: -20)
        #expect(session.perspectiveHorizontal == -20 && session.perspectiveVertical == 100)
    }

    /// Mask clicks map through the turned view: the canvas point of a photo point maps back to it.
    @Test func canvasMappingFollowsTheGeometry() throws {
        var geometry = GeometryAdjustments()
        geometry.quarterTurns = 3
        geometry.flipHorizontal = true
        geometry.straighten = 7
        geometry.crop = NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.7)
        let mapping = try #require(
            CanvasMapping(
                imageSize: CGSize(width: 300, height: 200), geometry: geometry,
                viewSize: CGSize(width: 800, height: 600)))
        let point = NormalizedPoint(x: 0.3, y: 0.6)
        let back = mapping.normalized(mapping.viewPoint(point))
        #expect(abs(back.x - point.x) < 1e-9 && abs(back.y - point.y) < 1e-9)
        // A drag along the screen moves along the photo's own (turned) axes.
        let delta = mapping.normalizedDelta(CGSize(width: 10, height: 0))
        #expect(abs(delta.dx) < 1e-9 || abs(delta.dy) > 1e-9)
    }
}

@MainActor
struct UserPresetSessionTests {
    private func makeSession() -> (EditorSession, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        UserPresetLibrary.shared = UserPresetLibrary(directory: directory)
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        return (session, directory)
    }

    @Test func savedPresetIsStoredListedAndApplicable() throws {
        let (session, directory) = makeSession()
        defer { try? FileManager.default.removeItem(at: directory) }
        session.setValue(1.2, for: .exposure)
        session.setValue(-50, for: .saturation)
        let saved = try session.saveUserPreset(title: "  Bright  ", groups: [.light])
        #expect(saved.title == "Bright")
        #expect(session.presetCollection == .user)
        #expect(session.presets(in: .user).map(\.id) == [saved.preset.id])

        // Stored on disk: a fresh library reads it back.
        let reloaded = UserPresetLibrary(directory: directory)
        #expect(reloaded.presets.map(\.id) == [saved.id])

        session.resetAll(actionName: "Reset")
        session.applyPreset(saved.preset, actionName: "Apply")
        #expect(session.recipe[.exposure] == 1.2)
        #expect(session.recipe[.saturation] == 0)  // color was not saved
        #expect(session.intactPreset?.preset.id == saved.preset.id)
        session.setPresetIntensity(50)
        #expect(abs(session.recipe[.exposure] - 0.6) < 1e-9)
        session.removePreset(actionName: "Remove")
        #expect(session.recipe[.exposure] == 0)
    }

    @Test func deletingRemovesTheFileButKeepsEdits() throws {
        let (session, directory) = makeSession()
        defer { try? FileManager.default.removeItem(at: directory) }
        session.setValue(0.5, for: .exposure)
        let suggested = UserPresetLibrary.shared.suggestedTitle()
        let saved = try session.saveUserPreset(title: "", groups: [.light])
        #expect(saved.title == suggested)
        session.applyPreset(saved.preset, actionName: "Apply")
        try UserPresetLibrary.shared.delete(saved.id)
        #expect(UserPresetLibrary(directory: directory).presets.isEmpty)
        #expect(session.recipe[.exposure] == 0.5)
    }

    @Test func shortcutsAreOffWhileNamingAPreset() {
        let (session, _) = makeSession()
        session.isSavePresetPresented = true
        #expect(session.isEditingText)
    }
}
