import DesignSystem
import EditModel
import SwiftUI

/// Inspector panel of the crop tool: format chips, portrait/landscape, cancel and done
/// (DESIGN_GUIDELINES.md §5). The box itself is edited on the canvas (`CropOverlay`).
struct CropPanel: View {
    @Bindable var session: EditorSession

    private let columns = [GridItem(.adaptive(minimum: 64), spacing: DS.Spacing.s)]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            SectionHeader(
                EditorTool.crop.title,
                isModified: !session.recipe.isNeutral(.geometry),
                resetLabel: String(localized: "Reset Crop", bundle: .module)
            ) {
                session.reset(.geometry, actionName: String(localized: "Reset Crop", bundle: .module))
            }

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Text(String(localized: "Aspect Ratio", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
                LazyVGrid(columns: columns, spacing: DS.Spacing.s) {
                    ForEach(CropAspect.Preset.allCases, id: \.self) { preset in
                        SelectableChip(title(for: preset), isSelected: session.cropAspect.preset == preset) {
                            session.selectCropPreset(preset)
                        }
                        .help(help(for: preset))
                    }
                }
            }

            Picker(String(localized: "Orientation", bundle: .module), selection: orientation) {
                Label(String(localized: "Landscape", bundle: .module), systemImage: "rectangle")
                    .tag(CropAspect.Orientation.landscape)
                Label(String(localized: "Portrait", bundle: .module), systemImage: "rectangle.portrait")
                    .tag(CropAspect.Orientation.portrait)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(!session.cropAspect.preset.hasOrientation)
            .accessibilityLabel(String(localized: "Orientation", bundle: .module))

            straightenSlider

            Text(hint)
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: DS.Spacing.s) {
                Button(String(localized: "Cancel", bundle: .module)) { session.cancelCrop() }
                    .help(String(localized: "Discard crop changes (Esc)", bundle: .module))
                    .frame(maxWidth: .infinity)
                Button(String(localized: "Done", bundle: .module)) { session.applyCrop() }
                    .buttonStyle(.borderedProminent)
                    .help(String(localized: "Apply crop (Return)", bundle: .module))
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
        }
    }

    /// Turns the photo; the frame shrinks automatically so no empty corners appear.
    private var straightenSlider: some View {
        AdjustmentSlider(
            String(localized: "Straighten", bundle: .module),
            value: Binding(get: { session.straighten }, set: { session.setStraighten($0) }),
            in: GeometryAdjustments.straightenRange,
            neutral: 0,
            step: 0.1,
            format: { value in
                value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)))
                    + "°"
            }
        ) { isEditing in
            if isEditing {
                session.beginStraighten()
            } else {
                session.endStraighten()
            }
        }
        .help(String(localized: "Turn the photo to level the horizon", bundle: .module))
    }

    private var orientation: Binding<CropAspect.Orientation> {
        Binding(
            get: { session.cropAspect.orientation },
            set: { session.setCropOrientation($0) })
    }

    private var hint: String {
        session.cropAspect.preset == .free
            ? String(
                localized: "Drag the edges or corners to crop freely. Drag inside the frame to move it.",
                bundle: .module)
            : String(
                localized: "The frame keeps the selected aspect ratio. Drag inside the frame to move it.",
                bundle: .module)
    }

    /// "Free", "Original", "1:1", or the ratio in the current orientation ("3:2" / "2:3").
    private func title(for preset: CropAspect.Preset) -> String {
        switch preset {
        case .free: return String(localized: "Free", bundle: .module)
        case .original: return String(localized: "Original", bundle: .module)
        default:
            guard let parts = preset.longToShort else { return "" }
            let isPortrait = session.cropAspect.orientation == .portrait && preset.hasOrientation
            return isPortrait ? "\(parts.short):\(parts.long)" : "\(parts.long):\(parts.short)"
        }
    }

    private func help(for preset: CropAspect.Preset) -> String {
        switch preset {
        case .free: String(localized: "Crop without a fixed aspect ratio", bundle: .module)
        case .original: String(localized: "Keep the photo's aspect ratio", bundle: .module)
        default: String(localized: "Aspect ratio \(title(for: preset))", bundle: .module)
        }
    }
}
