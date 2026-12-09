import Foundation

/// Creates and resolves file bookmarks. Abstracted so tests can run without the sandbox.
public protocol BookmarkCoding: Sendable {
    /// The caller must hold security-scoped access to `url` while this runs.
    func bookmark(for url: URL) throws -> Data
    /// Resolves `data`. `isStale` means the file moved or was replaced and the bookmark should be recreated.
    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool)
    /// `true` if the file `data` points to can be reached right now. `false` e.g. while its
    /// drive is disconnected. Must not mount volumes or show UI; called off the main actor.
    func isReachable(_ data: Data) -> Bool
}

extension BookmarkCoding {
    public func isReachable(_ data: Data) -> Bool {
        guard let url = try? resolve(data).url else { return false }
        return (try? url.checkResourceIsReachable()) ?? false
    }
}

/// App-scoped, security-scoped bookmarks (read-only), as required by the App Sandbox.
public struct SecurityScopedBookmarks: BookmarkCoding {
    public init() {}

    public func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    public func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        var isStale = false
        let url = try URL(
            resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], relativeTo: nil,
            bookmarkDataIsStale: &isStale)
        return (url, isStale)
    }

    public func isReachable(_ data: Data) -> Bool {
        var isStale = false
        // `.withoutMounting`: a disconnected network drive must not be mounted just to check it.
        guard
            let url = try? URL(
                resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                relativeTo: nil, bookmarkDataIsStale: &isStale)
        else { return false }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        return (try? url.checkResourceIsReachable()) ?? false
    }
}
