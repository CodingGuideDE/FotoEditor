import Foundation

/// Errors when reading an image file. Messages are user-facing; technical details go to the log.
public enum ImageLoadingError: Error, LocalizedError, Equatable {
    case unsupportedFormat(String)
    case unreadable(String)
    /// A RAW file whose camera is not (yet) supported by `CIRAWFilter` on this macOS version.
    case unsupportedCamera(fileName: String, camera: String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let name):
            String(localized: "“\(name)” is not a supported image format.", bundle: .module)
        case .unreadable(let name):
            String(
                localized:
                    "“\(name)” could not be read. The file may be damaged or the camera is not yet supported by macOS.",
                bundle: .module)
        case .unsupportedCamera(let name, let camera):
            String(
                localized: "The RAW format of “\(name)” is not yet supported by macOS (camera: \(camera)).",
                bundle: .module)
        }
    }
}
