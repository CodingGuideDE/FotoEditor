import Foundation

/// Encodes and decodes recipes, migrating older schema versions to the current one.
public enum RecipeCoder {
    public enum Error: Swift.Error, LocalizedError, Equatable {
        case unsupportedSchemaVersion(Int)

        public var errorDescription: String? {
            switch self {
            case .unsupportedSchemaVersion(let version):
                String(localized: "This edit was created with a newer app version (schema \(version)).", bundle: .module)
            }
        }
    }

    private struct VersionProbe: Decodable {
        var schemaVersion: Int
    }

    public static func encode(_ recipe: EditRecipe) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(recipe)
    }

    public static func decode(_ data: Data) throws -> EditRecipe {
        let decoder = JSONDecoder()
        let version = try decoder.decode(VersionProbe.self, from: data).schemaVersion
        guard version <= EditRecipe.currentSchemaVersion else {
            throw Error.unsupportedSchemaVersion(version)
        }
        // Migrations go here, one step per version:
        // if version < 2 { data = try migrateV1toV2(data) }
        return try decoder.decode(EditRecipe.self, from: data)
    }
}
