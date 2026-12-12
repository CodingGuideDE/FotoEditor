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

            orientationButtons

            perspectiveSection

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

    /// Turn by 90° and mirror (DESIGN_GUIDELINES.md §5 "Buttons für Drehen und Spiegeln").
    private var orientationButtons: some View {
        HStack(spacing: DS.Spacing.s) {
            orientationButton(
                String(localized: "Rotate Left", bundle: .module), shortcut: "⌘[", systemImage: "rotate.left"
            ) { session.rotate(clockwise: false) }
            orientationButton(
                String(localized: "Rotate Right", bundle: .module), shortcut: "⌘]", systemImage: "rotate.right"
            ) { session.rotate(clockwise: true) }
            orientationButton(
                String(localized: "Flip Horizontal", bundle: .module), shortcut: nil,
                systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right"
            ) { session.flipHorizontally() }
            orientationButton(
                String(localized: "Flip Vertical", bundle: .module), shortcut: nil,
                systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down"
            ) { session.flipVertically() }
        }
    }

    private func orientationButton(
        _ title: String, shortcut: String?, systemImage: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .help(shortcut.map { "\(title) (\($0))" } ?? title)
        .accessibilityLabel(title)
    }

    /// Straightens converging lines (buildings shot from below). Only edges grow, so the crop
    /// never gets empty corners.
    private var perspectiveSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(String(localized: "Perspective", bundle: .module))
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
            perspectiveSlider(
                String(localized: "Vertical", bundle: .module),
                help: String(
                    localized: "Straightens vertical lines that converge, e.g. buildings shot from below",
                    bundle: .module),
                value: Binding(get: { session.perspectiveVertical }, set: { session.setPerspective(vertical: $0) }))
            perspectiveSlider(
                String(localized: "Horizontal", bundle: .module),
                help: String(
                    localized: "Straightens horizontal lines that converge, e.g. a wall shot from the side",
                    bundle: .module),
                value: Binding(get: { session.perspectiveHorizontal }, set: { session.setPerspective(horizontal: $0) }))
        }
    }

    private func perspectiveSlider(_ title: String, help: String, value: Binding<Double>) -> some View {
        AdjustmentSlider(
            title, value: value, in: GeometryAdjustments.perspectiveRange, neutral: 0,
            format: { $0.rounded().formatted(.number.sign(strategy: .always(includingZero: false))) }
        ) { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(actionName: String(localized: "Perspective", bundle: .module))
            }
        }
        .help(help)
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
