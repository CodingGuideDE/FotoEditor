import AppKit
import DesignSystem
import EditModel
import SwiftUI

/// Draws lasso outlines with the mouse: drag around an area, releasing closes the outline and
/// adds it to the mask. Existing outlines are shown as guides (dashed = subtracted).
struct LassoCanvasLayer: View {
    @Bindable var session: EditorSession
    let maskID: UUID
    let lasso: LassoMask
    let mapping: CanvasMapping

    /// The outline being drawn, in view points. Not part of the recipe until it is closed.
    @State private var draft: [CGPoint] = []

    var body: some View {
        Canvas { context, _ in
            context.clip(to: Path(mapping.visibleRect))
            for region in lasso.regions where region.enclosesArea {
                context.strokeGuide(
                    outline(region.points.map(mapping.viewPoint), closed: true), dashed: region.isSubtracting)
            }
            if draft.count > 1 {
                context.strokeGuide(outline(draft, closed: false), dashed: isSubtracting)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(MaskCanvasOverlay.space))
                .onChanged { value in
                    if draft.isEmpty { draft = [value.startLocation] }
                    draft.append(value.location)
                }
                .onEnded { _ in
                    let points = draft.map(mapping.normalized)
                    let subtracting = isSubtracting
                    draft = []
                    session.addLassoRegion(
                        points, to: maskID, isSubtracting: subtracting,
                        actionName: subtracting
                            ? String(localized: "Subtract from Lasso", bundle: .module)
                            : String(localized: "Draw Lasso", bundle: .module))
                }
        )
        .pointerStyle(.rectSelection)  // crosshair
        .accessibilityLabel(
            String(localized: "Draw around an area of the photo to add it to the mask", bundle: .module))
    }

    /// Subtract mode from the panel, inverted while ⌥ is held.
    private var isSubtracting: Bool {
        session.maskEditing.isLassoSubtracting != NSEvent.modifierFlags.contains(.option)
    }

    private func outline(_ points: [CGPoint], closed: Bool) -> Path {
        var path = Path()
        path.addLines(points)
        if closed { path.closeSubpath() }
        return path
    }
}
