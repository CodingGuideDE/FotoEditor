import EditModel
import Foundation
import MediaIO
import Observation
import RenderEngine
import os

/// State of the export sheet. Settings and selected formats are remembered between exports.
@MainActor
@Observable
final class ExportModel {
    enum SizeMode: String, CaseIterable, Identifiable {
        case original, longEdge, percent
        var id: String { rawValue }
    }

    enum State: Equatable {
        case idle
        case exporting(done: Int, total: Int)
        case finished([URL])
        case failed(String)
    }

    var settings: ExportSettings { didSet { persist() } }
    var selectedFormatIDs: Set<String> { didSet { persist() } }
    private(set) var sourceInfo: ExportSourceInfo?
    private(set) var state: State = .idle

    // Size editing keeps both values so switching modes doesn't lose them.
    var sizeMode: SizeMode { didSet { applySize() } }
    var longEdge: Int { didSet { applySize() } }
    var percent: Int { didSet { applySize() } }

    let availableFormats = ExportFormat.available

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let service = ExportService()
    @ObservationIgnored private var exportTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")

    private static let settingsKey = "export.settings.v1"
    private static let formatsKey = "export.formats.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.settingsKey).flatMap {
            try? JSONDecoder().decode(ExportSettings.self, from: $0)
        }
        let settings = stored ?? ExportSettings()
        self.settings = settings
        let available = Set(ExportFormat.available.map(\.id))
        let storedFormats = Set(defaults.stringArray(forKey: Self.formatsKey) ?? []).intersection(available)
        self.selectedFormatIDs = storedFormats.isEmpty ? [ExportFormat.jpeg.id] : storedFormats

        switch settings.size {
        case .original: (sizeMode, longEdge, percent) = (.original, 2048, 50)
        case .longEdge(let edge): (sizeMode, longEdge, percent) = (.longEdge, edge, 50)
        case .percent(let value): (sizeMode, longEdge, percent) = (.percent, 2048, value)
        }
    }

    // MARK: Derived

    var selectedFormats: [ExportFormat] {
        availableFormats.filter { selectedFormatIDs.contains($0.id) }
    }

    var hasLossySelection: Bool { selectedFormats.contains(where: \.isLossy) }
    var isExporting: Bool { if case .exporting = state { true } else { false } }
    var canExport: Bool { !selectedFormats.isEmpty && !isExporting }

    func resolved(for format: ExportFormat) -> ResolvedExportOptions? {
        sourceInfo.map { ResolvedExportOptions(settings: settings, format: format, source: $0) }
    }

    func toggle(_ format: ExportFormat) {
        if selectedFormatIDs.contains(format.id) {
            selectedFormatIDs.remove(format.id)
        } else {
            selectedFormatIDs.insert(format.id)
        }
        if case .finished = state { state = .idle }
    }

    // MARK: Actions

    func loadSourceInfo(for url: URL) async {
        sourceInfo = await Task.detached(priority: .userInitiated) { try? ExportSourceInfo.read(from: url) }.value
    }

    /// `recipe` is a value copy, so edits made during the export don't affect it.
    func export(sourceURL: URL, recipe: EditRecipe, to directory: URL) {
        let formats = selectedFormats
        guard !formats.isEmpty else { return }
        state = .exporting(done: 0, total: formats.count)
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: recipe, settings: settings, formats: formats, directory: directory)
        exportTask = Task {
            let access = SecurityScopedAccess(url: directory)
            defer { _ = access }
            do {
                let urls = try await service.export(job) { done in
                    // The export task already holds `self` until the export ends; a weak capture
                    // here would not shorten that.
                    Task { @MainActor in self.state = .exporting(done: done, total: formats.count) }
                }
                state = .finished(urls)
            } catch is CancellationError {
                state = .idle
            } catch {
                logger.error("Export failed: \(error.localizedDescription, privacy: .public)")
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        exportTask?.cancel()
    }

    // MARK: Persistence

    private func applySize() {
        switch sizeMode {
        case .original: settings.size = .original
        case .longEdge: settings.size = .longEdge(max(longEdge, 1))
        case .percent: settings.size = .percent(min(max(percent, 1), 100))
        }
    }

    private func persist() {
        do {
            defaults.set(try JSONEncoder().encode(settings), forKey: Self.settingsKey)
        } catch {
            logger.error("Saving export settings failed: \(error.localizedDescription, privacy: .public)")
        }
        defaults.set(Array(selectedFormatIDs), forKey: Self.formatsKey)
    }
}
