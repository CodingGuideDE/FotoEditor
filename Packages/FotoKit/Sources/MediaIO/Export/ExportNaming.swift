import Foundation

/// File names for exports. Existing files – including the original – are never overwritten:
/// "IMG_2041.jpg" becomes "IMG_2041 2.jpg", "IMG_2041 3.jpg", … like the Finder does.
public enum ExportNaming {
    public static func destinationURL(
        in directory: URL, baseName: String, format: ExportFormat,
        fileManager: FileManager = .default
    ) -> URL {
        let first = directory.appendingPathComponent(baseName).appendingPathExtension(format.fileExtension)
        guard fileManager.fileExists(atPath: first.path) else { return first }
        var counter = 2
        while true {
            let candidate = directory.appendingPathComponent("\(baseName) \(counter)")
                .appendingPathExtension(format.fileExtension)
            if !fileManager.fileExists(atPath: candidate.path) { return candidate }
            counter += 1
        }
    }
}
