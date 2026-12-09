import AppKit
import DesignSystem
import EditModel
import SwiftUI

/// Clicking objects on the canvas: the first click picks the object under it, further clicks add
/// (+) or take away (−) areas; ⌥ switches between the two. Each click is shown as a marker;
/// clicking a marker removes that click.
struct ObjectCanvasLayer: View {
    @Bindable var session: EditorSession
    let maskID: UUID
    let object: ObjectMask
    let mapping: CanvasMapping

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture(coordinateSpace: .named(MaskCanvasOverlay.space))
                        .onEnded { value in click(at: value.location) }
                )
                .pointerStyle(.rectSelection)  // crosshair
            ForEach(Array(object.prompts.enumerated()), id: \.offset) { index, prompt in
                marker(prompt, index: index)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            String(localized: "Click an object in the photo to select it", bundle: .module))
    }

    private func click(at location: CGPoint) {
        guard mapping.visibleRect.contains(location) else { return }
        let excluding = isExcluding
        session.addObjectClick(
            at: mapping.normalized(location), to: maskID, excluding: excluding,
            actionName: object.seed == nil
                ? String(localized: "Select Object", bundle: .module)
                : excluding
                    ? String(localized: "Remove Area", bundle: .module)
                    : String(localized: "Add Area", bundle: .module))
    }

    private func marker(_ prompt: ObjectMask.Prompt, index: Int) -> some View {
        Image(systemName: prompt.isExcluded ? "minus.circle.fill" : "plus.circle.fill")
            .resizable()
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color.maskGuideShadow, Color.maskHandle)
            .shadow(color: .maskGuideShadow, radius: 2)
            .frame(width: DS.Size.maskHandleHitArea, height: DS.Size.maskHandleHitArea)
            .contentShape(Circle())
            .position(mapping.viewPoint(prompt.point))
            .onTapGesture {
                session.removeObjectClick(
                    at: index, of: maskID, actionName: String(localized: "Remove Click", bundle: .module))
            }
            .pointerStyle(.link)
            .help(String(localized: "Click to remove this point", bundle: .module))
            .accessibilityLabel(
                prompt.isExcluded
                    ? String(localized: "Removed area", bundle: .module)
                    : String(localized: "Added area", bundle: .module)
            )
            .accessibilityAddTraits(.isButton)
    }

    /// Mode from the panel, inverted while ⌥ is held.
    private var isExcluding: Bool {
        session.maskEditing.isObjectExcluding != NSEvent.modifierFlags.contains(.option)
    }
}

/// Panel settings of an object mask: what to click, add/remove mode, progress and start over.
struct ObjectSettings: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    private var object: ObjectMask? { session.objectMask(of: mask.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            if !EditorSession.supportsObjectMasks {
                hint(String(localized: "Object masks need macOS 27 or later.", bundle: .module))
            } else if let object {
                if object.seed == nil {
                    hint(String(localized: "Click the object you want to edit.", bundle: .module))
                } else {
                    Picker(
                        String(localized: "Click Mode", bundle: .module),
                        selection: session.maskEditing.binding(\.isObjectExcluding)
                    ) {
                        Text(String(localized: "Add", bundle: .module)).tag(false)
                        Text(String(localized: "Subtract", bundle: .module)).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    hint(
                        String(
                            localized:
                                "Click more areas to add them to the object. Hold ⌥ to switch between adding and removing. Click a point to delete it.",
                            bundle: .module))
                    status(object)
                    if !object.canAddPrompt {
                        hint(
                            String(
                                localized:
                                    "An object takes at most \(ObjectMask.maximumPrompts) clicks. Delete a point to place another.",
                                bundle: .module))
                    }
                    featherSlider(object)
                    Button(String(localized: "Start Over", bundle: .module)) {
                        session.clearObjectClicks(
                            of: mask.id, actionName: String(localized: "Start Over", bundle: .module))
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    /// Softens the detected edge. Blurring happens on the GPU, so dragging never runs Vision again.
    private func featherSlider(_ object: ObjectMask) -> some View {
        AdjustmentSlider(
            String(localized: "Feather", bundle: .module),
            value: Binding(
                get: { object.feather },
                set: { value in
                    session.updateShape(of: mask.id) { kind in
                        guard case .object(var object) = kind else { return }
                        let range = ObjectMask.featherRange
                        object.feather = min(max(value, range.lowerBound), range.upperBound)
                        kind = .object(object)
                    }
                }),
            in: ObjectMask.featherRange, neutral: ObjectMask.defaultFeather,
            format: MaskShapeSettings.integer
        ) { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(actionName: String(localized: "Change Feather", bundle: .module))
            }
        }
    }

    @ViewBuilder private func status(_ object: ObjectMask) -> some View {
        switch session.maskEditing.objectStatus {
        case .downloadingModel:
            progress(String(localized: "Downloading the object detection model…", bundle: .module))
        case .failed where !session.isObjectMaskReady(object):
            hint(String(localized: "The object could not be detected.", bundle: .module))
            Button(String(localized: "Try Again", bundle: .module)) { session.retryObjectMasks() }
                .controlSize(.small)
        default:
            if !session.isObjectMaskReady(object) {
                progress(String(localized: "Detecting object…", bundle: .module))
            }
        }
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: DS.Spacing.s) {
            ProgressView().controlSize(.small)
            Text(text)
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
