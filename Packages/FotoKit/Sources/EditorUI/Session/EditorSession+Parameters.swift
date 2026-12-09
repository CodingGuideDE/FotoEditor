import EditModel
import Foundation

extension EditorSession {
    /// Sets `parameters` back to their neutral values as one undo step, e.g. one section of a
    /// panel that shares its group with another section (Detail: sharpening / noise reduction).
    public func resetParameters(_ parameters: [ParameterID], actionName: String) {
        let before = recipe
        for parameter in parameters {
            setValue(ParameterDescriptor.descriptor(for: parameter).neutral, for: parameter)
        }
        registerUndo(restoring: before, actionName: actionName)
    }
}
