import EditModel
import Foundation
import Observation
import os

/// The user's own presets (PRODUCT_SPEC.md §8), one `.fotopreset` JSON file each in
/// Application Support/FotoEditor/Presets. Shared by all open photos.
@MainActor
@Observable
public final class UserPresetLibrary {
    /// The app's library. Tests replace it with one in a temporary directory.
    public static var shared = UserPresetLibrary(directory: defaultDirectory)

    /// Oldest first, so new presets appear at the end of the grid.
    public private(set) var presets: [UserPreset] = []

    /// `nil` keeps the presets in memory only.
    @ObservationIgnored let directory: URL?
    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    static var defaultDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("FotoEditor", isDirectory: true)
            .appendingPathComponent("Presets", isDirectory: true)
    }

    /// Reads all presets in `directory`. The files are a few kilobytes, so this is quick;
    /// unreadable files are skipped and logged.
    public init(directory: URL?) {
        self.directory = directory
        guard let directory,
            let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { return }
        presets =
            files
            .filter { $0.pathExtension == UserPreset.fileExtension }
            .compactMap { file in
                do {
                    return try UserPreset.decoded(from: Data(contentsOf: file))
                } catch {
                    logger.error("Skipping preset \(file.lastPathComponent, privacy: .public): \(error)")
                    return nil
                }
            }
            .sorted { $0.created < $1.created }
    }

    /// The presets as `Preset`s, for applying and recognizing them.
    public var catalog: [Preset] { presets.map(\.preset) }

    public func preset(id: String) -> UserPreset? {
        presets.first { $0.preset.id == id }
    }

    /// Adds `preset` (or replaces the one with its ID) and writes its file.
    public func save(_ preset: UserPreset) throws {
        try write(preset)
        if let index = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[index] = preset
        } else {
            presets.append(preset)
        }
    }

    public func rename(_ id: UUID, to title: String) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var preset = presets.first(where: { $0.id == id }) else { return }
        preset.title = trimmed
        try save(preset)
    }

    /// Removes the preset and its file. Photos it was applied to keep their values.
    public func delete(_ id: UUID) throws {
        if let file = file(for: id), FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        presets.removeAll { $0.id == id }
    }

    /// A title not used yet: "Preset 1", "Preset 2" …
    public func suggestedTitle() -> String {
        var number = presets.count + 1
        while presets.contains(where: { $0.title == Self.title(number) }) { number += 1 }
        return Self.title(number)
    }

    private static func title(_ number: Int) -> String {
        String(localized: "Preset \(number)", bundle: .module)
    }

    private func file(for id: UUID) -> URL? {
        directory?.appendingPathComponent(id.uuidString).appendingPathExtension(UserPreset.fileExtension)
    }

    private func write(_ preset: UserPreset) throws {
        guard let directory, let file = file(for: preset.id) else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try preset.encoded().write(to: file, options: .atomic)
    }
}
