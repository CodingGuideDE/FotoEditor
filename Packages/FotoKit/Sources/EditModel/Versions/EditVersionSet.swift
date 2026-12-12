import Foundation

/// One named edit of a photo. All versions of a photo apply to the same original
/// (PRODUCT_SPEC.md §8 "Versionen", ADR-009).
public struct EditVersion: Sendable, Hashable, Identifiable {
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public var recipe: EditRecipe

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), recipe: EditRecipe) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.recipe = recipe
    }
}

/// The versions of one photo and which of them is edited. Never empty: a photo without
/// versions has exactly one ("Version 1").
public struct EditVersionSet: Sendable, Hashable {
    public private(set) var versions: [EditVersion]
    public private(set) var activeID: UUID

    /// A single version holding `recipe`.
    public init(recipe: EditRecipe) {
        let version = EditVersion(name: Self.defaultName(number: 1), recipe: recipe)
        versions = [version]
        activeID = version.id
    }

    /// `activeID` falls back to the first version when it names none of `versions`.
    public init?(versions: [EditVersion], activeID: UUID) {
        guard let first = versions.first else { return nil }
        self.versions = versions
        self.activeID = versions.contains { $0.id == activeID } ? activeID : first.id
    }

    public var active: EditVersion {
        versions.first { $0.id == activeID } ?? versions[0]
    }

    public var hasSeveral: Bool { versions.count > 1 }

    /// Stores the current edit of the active version.
    public mutating func updateActive(_ recipe: EditRecipe) {
        guard let index = versions.firstIndex(where: { $0.id == activeID }) else { return }
        versions[index].recipe = recipe
    }

    /// Adds a version with `recipe` after the existing ones and makes it active.
    @discardableResult
    public mutating func add(_ recipe: EditRecipe, name: String? = nil) -> EditVersion {
        let version = EditVersion(name: name ?? nextDefaultName, recipe: recipe)
        versions.append(version)
        activeID = version.id
        return version
    }

    /// Makes `id` the active version. Returns its edit, or `nil` if there is no such version.
    @discardableResult
    public mutating func activate(_ id: UUID) -> EditRecipe? {
        guard let version = versions.first(where: { $0.id == id }) else { return nil }
        activeID = id
        return version.recipe
    }

    /// An empty name (after trimming) keeps the old one.
    public mutating func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = versions.firstIndex(where: { $0.id == id }) else { return }
        versions[index].name = trimmed
    }

    /// Removes `id` unless it is the last version. When the active version is removed, its
    /// neighbor (the next one, or the previous one at the end) becomes active.
    @discardableResult
    public mutating func remove(_ id: UUID) -> Bool {
        guard hasSeveral, let index = versions.firstIndex(where: { $0.id == id }) else { return false }
        versions.remove(at: index)
        if activeID == id {
            activeID = versions[min(index, versions.count - 1)].id
        }
        return true
    }

    /// "Version n" with n one above the highest number in use, so names stay unique after deletes.
    public var nextDefaultName: String {
        let prefix = Self.defaultName(number: 0).dropLast()
        let numbers = versions.compactMap { version -> Int? in
            guard version.name.hasPrefix(prefix) else { return nil }
            return Int(version.name.dropFirst(prefix.count))
        }
        return Self.defaultName(number: max(numbers.max() ?? 0, versions.count) + 1)
    }

    static func defaultName(number: Int) -> String {
        String(localized: "Version \(number)", bundle: .module)
    }
}

/// Stores a version set as JSON. Each edit is encoded with `RecipeCoder`, so old versions are
/// migrated like any other recipe when they are read.
public enum EditVersionCoder {
    private struct Stored: Codable {
        var activeID: UUID
        var versions: [StoredVersion]
    }

    private struct StoredVersion: Codable {
        var id: UUID
        var name: String
        var createdAt: Date
        var recipe: Data
    }

    public static func encode(_ set: EditVersionSet) throws -> Data {
        let stored = Stored(
            activeID: set.activeID,
            versions: try set.versions.map {
                StoredVersion(
                    id: $0.id, name: $0.name, createdAt: $0.createdAt, recipe: try RecipeCoder.encode($0.recipe))
            })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(stored)
    }

    public static func decode(_ data: Data) throws -> EditVersionSet {
        let stored = try JSONDecoder().decode(Stored.self, from: data)
        let versions = try stored.versions.map {
            EditVersion(id: $0.id, name: $0.name, createdAt: $0.createdAt, recipe: try RecipeCoder.decode($0.recipe))
        }
        guard let set = EditVersionSet(versions: versions, activeID: stored.activeID) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No versions"))
        }
        return set
    }
}
