import Foundation

/// Errors from the photo catalog. Messages are user-facing; technical details go to the log.
public enum LibraryError: Error, LocalizedError, Equatable {
    /// The original was moved, renamed outside the bookmark's reach, deleted or is on an unmounted volume.
    case fileMissing(String)

    public var errorDescription: String? {
        switch self {
        case .fileMissing(let name):
            String(
                localized:
                    "The original of “\(name)” could not be found. It may have been moved, deleted or be on a disconnected drive.",
                bundle: .module)
        }
    }
}
