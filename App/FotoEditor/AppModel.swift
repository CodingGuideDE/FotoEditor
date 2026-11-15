import EditorUI
import Foundation
import MediaIO
import Observation

/// App-level navigation state: which photo (if any) is open.
@MainActor
@Observable
final class AppModel {
    var session: EditorSession?
    var isImporterPresented = false
    var alertMessage: String?

    func open(_ url: URL) {
        guard SupportedFormats.canImport(url) else {
            alertMessage = String(localized: "“\(url.lastPathComponent)” is not a supported image format.")
            return
        }
        session = EditorSession(url: url)
    }

    func closePhoto() {
        session = nil
    }
}
