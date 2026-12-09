import CoreImage
import EditModel
import Foundation
import Masking
import Testing

@testable import EditorUI
@testable import MediaIO

/// Vision accepts at most `ObjectMask.maximumPrompts` clicks per object. Recipes must never ask
/// it for more, or the mask fails when the photo is opened again.
@MainActor
struct ObjectMaskLimitTests {
    private func point(_ index: Int) -> NormalizedPoint {
        NormalizedPoint(x: 0.1 + Double(index % 5) * 0.15, y: 0.1 + Double(index / 5) * 0.2)
    }

    @Test func noClickBeyondTheLimit() throws {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        session.selectedTool = .masks
        session.addMask(.object, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        for index in 0..<(ObjectMask.maximumPrompts + 3) {
            session.addObjectClick(at: point(index), to: id, excluding: index % 3 == 2, actionName: "Click")
        }
        let object = try #require(session.objectMask(of: id))
        #expect(object.prompts.count == ObjectMask.maximumPrompts)
        #expect(!object.canAddPrompt)

        // Deleting a point makes room again.
        session.removeObjectClick(at: 3, of: id, actionName: "Remove")
        #expect(session.objectMask(of: id)?.canAddPrompt == true)
    }

    /// Recipes saved before the limit keep their clicks; Vision only sees the first ones, which
    /// is what the editor showed when they were made.
    @Test func olderRecipesWithMoreClicksUseTheFirstOnes() {
        let prompts = (0..<16).map { ObjectMask.Prompt(point: point($0), isExcluded: $0 % 4 == 3) }
        let object = ObjectMask(prompts: prompts, feather: 30)
        #expect(object.detection.prompts == Array(prompts.prefix(ObjectMask.maximumPrompts)))
        #expect(object.detection.feather == ObjectMask.defaultFeather)
        #expect(object.prompts.count == 16, "the recipe itself is unchanged")
        #expect(object.detection.seed == object.seed)

        var recipe = EditRecipe()
        recipe.masks = [LocalAdjustmentMask(name: "Object", components: [MaskComponent(kind: .object(object))])]
        #expect(recipe.objectMasks.map(\.prompts.count) == [ObjectMask.maximumPrompts])
    }
}
