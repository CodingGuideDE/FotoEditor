import AppKit
import DesignSystem
import EditModel
import SwiftUI

/// Picking detected objects on the canvas: the object under the pointer is tinted, a click
/// selects only it, ⇧-click adds or removes it.
struct SubjectCanvasLayer: View {
    @Bindable var session: EditorSession
    let maskID: UUID
    let subject: SubjectMask
    let mapping: CanvasMapping

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .named(MaskCanvasOverlay.space)) { phase in
                switch phase {
                case .active(let location) where mapping.visibleRect.contains(location):
                    session.hoverObject(at: mapping.normalized(location), target: subject.target)
                default:
                    session.hoverObject(at: nil, target: subject.target)
                }
            }
            .gesture(
                SpatialTapGesture(coordinateSpace: .named(MaskCanvasOverlay.space))
                    .onEnded { value in
                        guard mapping.visibleRect.contains(value.location) else { return }
                        let extending = NSEvent.modifierFlags.contains(.shift)
                        session.pickObject(
                            at: mapping.normalized(value.location), in: maskID, extending: extending,
                            actionName: String(localized: "Select Object", bundle: .module))
                    }
            )
            .onDisappear { session.hoverObject(at: nil, target: subject.target) }
            .pointerStyle(session.maskEditing.hoveredObject == nil ? .default : .link)
            .accessibilityLabel(String(localized: "Click an object in the photo to select it", bundle: .module))
    }
}

/// Panel settings of a subject, person or background mask: detection status, how many objects
/// are selected and how to change that.
struct SubjectSettings: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask
    let shape: MaskShape

    private var subject: SubjectMask? { session.subjectMask(of: mask.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            if let subject {
                status(subject)
            }
        }
    }

    @ViewBuilder private func status(_ subject: SubjectMask) -> some View {
        let objects = session.detectedObjects(subject.target.detection)
        if session.maskEditing.detectionStatus == .failed, objects == nil {
            hint(String(localized: "The photo could not be analyzed.", bundle: .module))
            Button(String(localized: "Try Again", bundle: .module)) { session.retrySubjectDetection() }
                .controlSize(.small)
        } else if let objects {
            if objects.count == 0 {
                hint(emptyText(subject.target))
            } else {
                let selected = objects.objects(selectedBy: subject.points).count
                Text(selectionText(selected: selected, total: objects.count, all: subject.selectsAllObjects))
                    .font(.controlLabel)
                    .foregroundStyle(Color.textPrimary)
                hint(pickHint(subject.target))
                Button(String(localized: "Select All", bundle: .module)) {
                    session.selectAllObjects(
                        in: mask.id, actionName: String(localized: "Select All Objects", bundle: .module))
                }
                .controlSize(.small)
                .disabled(subject.selectsAllObjects)
            }
        } else {
            HStack(spacing: DS.Spacing.s) {
                ProgressView().controlSize(.small)
                Text(String(localized: "Analyzing photo…", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
            }
        }
    }

    private func selectionText(selected: Int, total: Int, all: Bool) -> String {
        if all {
            String(localized: "All \(total) detected objects selected", bundle: .module)
        } else {
            String(localized: "\(selected) of \(total) objects selected", bundle: .module)
        }
    }

    private func emptyText(_ target: SubjectMask.Target) -> String {
        switch target {
        case .person: String(localized: "No people found in this photo.", bundle: .module)
        case .subject, .background: String(localized: "No subject found in this photo.", bundle: .module)
        }
    }

    private func pickHint(_ target: SubjectMask.Target) -> String {
        switch target {
        case .background:
            String(
                localized:
                    "Click a subject to keep only it out of the background. ⇧-click adds or removes subjects.",
                bundle: .module)
        case .subject, .person:
            String(
                localized: "Click an object to select only it. ⇧-click adds or removes objects.", bundle: .module)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
