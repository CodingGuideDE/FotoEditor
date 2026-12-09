import AppKit
import DesignSystem
import MediaIO
import SwiftUI

/// Export dialog: pick one or more formats; all share the same quality settings.
struct ExportSheet: View {
    let session: EditorSession
    @State private var model = ExportModel()
    @State private var isPickingFolder = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                formatSection
                qualitySection
                sizeSection
                metadataSection
                outputSection
            }
            .formStyle(.grouped)
            .disabled(model.isExporting)

            Divider()
            footer
                .padding(DS.Spacing.l)
        }
        .frame(width: 480)
        .frame(minHeight: 560)
        .task { await model.loadSourceInfo(for: session.url) }
        .fileImporter(isPresented: $isPickingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let directory) = result {
                model.export(sourceURL: session.url, recipe: session.recipe, to: directory)
            }
        }
        .fileDialogDefaultDirectory(session.url.deletingLastPathComponent())
        .fileDialogConfirmationLabel(Text(String(localized: "Export Here", bundle: .module)))
        .fileDialogMessage(Text(String(localized: "Choose a folder for the exported files.", bundle: .module)))
    }

    // MARK: Sections

    private var formatSection: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: DS.Spacing.s)], spacing: DS.Spacing.s) {
                ForEach(model.availableFormats) { format in
                    Toggle(
                        isOn: Binding(
                            get: { model.selectedFormatIDs.contains(format.id) }, set: { _ in model.toggle(format) })
                    ) {
                        Text(format.displayName)
                            .frame(maxWidth: .infinity)
                    }
                    .toggleStyle(.button)
                    .controlSize(.large)
                }
            }
            .padding(.vertical, DS.Spacing.xs)
        } header: {
            Text(String(localized: "Formats", bundle: .module))
        } footer: {
            Text(
                String(
                    localized: "Select several formats to export them all at once with the same settings.",
                    bundle: .module)
            )
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
        }
    }

    private var qualitySection: some View {
        Section(String(localized: "Quality", bundle: .module)) {
            if model.hasLossySelection {
                LabeledContent(String(localized: "Compression Quality", bundle: .module)) {
                    HStack {
                        Slider(value: $model.settings.quality, in: 0.3...1, step: 0.01)
                        Text(model.settings.quality.formatted(.percent.precision(.fractionLength(0))))
                            .font(.controlValue)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            Picker(String(localized: "Bit Depth", bundle: .module), selection: $model.settings.bitDepth) {
                Text(String(localized: "Same as Original", bundle: .module)).tag(ExportSettings.BitDepth.matchSource)
                Text(String(localized: "8 Bit", bundle: .module)).tag(ExportSettings.BitDepth.eight)
                Text(String(localized: "Highest (16 Bit)", bundle: .module)).tag(ExportSettings.BitDepth.high)
            }
            Picker(String(localized: "Color Space", bundle: .module), selection: $model.settings.colorSpace) {
                Text(String(localized: "Same as Original", bundle: .module)).tag(
                    ExportSettings.ColorSpaceOption.matchSource)
                Divider()
                Text("sRGB").tag(ExportSettings.ColorSpaceOption.sRGB)
                Text("Display P3").tag(ExportSettings.ColorSpaceOption.displayP3)
                Text("Adobe RGB (1998)").tag(ExportSettings.ColorSpaceOption.adobeRGB)
                Text("ProPhoto RGB").tag(ExportSettings.ColorSpaceOption.proPhotoRGB)
            }
        }
    }

    private var sizeSection: some View {
        Section(String(localized: "Size", bundle: .module)) {
            Picker(String(localized: "Size", bundle: .module), selection: $model.sizeMode) {
                Text(String(localized: "Original", bundle: .module)).tag(ExportModel.SizeMode.original)
                Text(String(localized: "Long Edge", bundle: .module)).tag(ExportModel.SizeMode.longEdge)
                Text(String(localized: "Percentage", bundle: .module)).tag(ExportModel.SizeMode.percent)
            }
            switch model.sizeMode {
            case .original:
                EmptyView()
            case .longEdge:
                TextField(String(localized: "Long Edge", bundle: .module), value: $model.longEdge, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .overlay(alignment: .trailing) { unit("px") }
            case .percent:
                TextField(String(localized: "Percentage", bundle: .module), value: $model.percent, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .overlay(alignment: .trailing) { unit("%") }
            }
        }
    }

    private var metadataSection: some View {
        Section(String(localized: "Metadata", bundle: .module)) {
            Picker(String(localized: "Metadata", bundle: .module), selection: $model.settings.metadata) {
                Text(String(localized: "Keep All", bundle: .module)).tag(ExportSettings.MetadataPolicy.all)
                Text(String(localized: "Remove Location", bundle: .module)).tag(
                    ExportSettings.MetadataPolicy.withoutLocation)
                Text(String(localized: "Remove All", bundle: .module)).tag(ExportSettings.MetadataPolicy.none)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    /// What will actually be written per format – makes format limits (e.g. JPEG = 8 bit) visible.
    private var outputSection: some View {
        Section(String(localized: "Output", bundle: .module)) {
            if model.selectedFormats.isEmpty {
                Text(String(localized: "Select at least one format.", bundle: .module))
                    .foregroundStyle(Color.textSecondary)
            }
            ForEach(model.selectedFormats) { format in
                LabeledContent(format.displayName) {
                    Text(summary(for: format))
                        .font(.captionText.monospacedDigit())
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        HStack(spacing: DS.Spacing.m) {
            status
            Spacer()
            switch model.state {
            case .exporting:
                Button(String(localized: "Stop", bundle: .module), role: .cancel) { model.cancel() }
            case .finished(let urls):
                Button(String(localized: "Show in Finder", bundle: .module)) {
                    NSWorkspace.shared.activateFileViewerSelecting(urls)
                }
                Button(String(localized: "Done", bundle: .module)) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            case .idle, .failed:
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(String(localized: "Export…", bundle: .module)) { isPickingFolder = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canExport)
            }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch model.state {
        case .idle:
            EmptyView()
        case .exporting(let done, let total):
            HStack(spacing: DS.Spacing.s) {
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .frame(width: 120)
                Text(String(localized: "Exporting \(done) of \(total)…", bundle: .module))
                    .font(.captionText)
            }
        case .finished(let urls):
            Label(
                String(localized: "\(urls.count) files exported", bundle: .module), systemImage: "checkmark.circle.fill"
            )
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.captionText)
                .foregroundStyle(Color.clipHighlights)
                .lineLimit(2)
        }
    }

    // MARK: Helpers

    private func unit(_ text: String) -> some View {
        Text(text)
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .padding(.trailing, DS.Spacing.s)
    }

    private func summary(for format: ExportFormat) -> String {
        guard let options = model.resolved(for: format) else { return "…" }
        var parts = [
            String(localized: "\(options.storedBitDepth) Bit", bundle: .module),
            options.colorSpaceName,
            "\(Int(options.pixelSize.width)) × \(Int(options.pixelSize.height)) px",
        ]
        if format.isLossy {
            parts.append(options.quality.formatted(.percent.precision(.fractionLength(0))))
        } else {
            parts.append(String(localized: "lossless", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }
}
