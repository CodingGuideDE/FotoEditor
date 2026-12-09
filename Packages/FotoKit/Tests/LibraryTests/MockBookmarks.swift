import Foundation
import Synchronization

@testable import Library

/// Encodes the file path as bookmark data. Can simulate stale and unresolvable bookmarks.
final class MockBookmarks: BookmarkCoding {
    private let stalePaths = Mutex<Set<String>>([])

    struct Unresolvable: Error {}

    func markStale(_ url: URL) {
        stalePaths.withLock { _ = $0.insert(url.path) }
    }

    func bookmark(for url: URL) throws -> Data {
        Data(url.path.utf8)
    }

    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        let path = String(decoding: data, as: UTF8.self)
        guard FileManager.default.fileExists(atPath: path) else { throw Unresolvable() }
        let isStale = stalePaths.withLock { $0.remove(path) != nil }
        return (URL(fileURLWithPath: path), isStale)
    }
}
