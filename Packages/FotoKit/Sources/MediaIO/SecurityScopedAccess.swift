import Foundation

/// Holds sandbox access to a user-selected file for as long as this object lives.
///
/// URLs from the open panel or drag & drop are security-scoped; access must be started
/// before reading and stopped afterwards. Tying it to object lifetime makes it impossible
/// to forget `stopAccessingSecurityScopedResource()`.
public final class SecurityScopedAccess: Sendable {
    public let url: URL
    private let didStartAccess: Bool

    public init(url: URL) {
        self.url = url
        self.didStartAccess = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if didStartAccess {
            url.stopAccessingSecurityScopedResource()
        }
    }
}
