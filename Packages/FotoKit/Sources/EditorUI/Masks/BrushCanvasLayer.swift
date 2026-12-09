import DesignSystem
import EditModel
import SwiftUI

/// Paints the selected brush mask with the mouse and shows the brush size as a circle
/// (outer = brush radius, dashed inner = solid core of a soft brush).
struct BrushCanvasLayer: View {
    @Bindable var session: EditorSession
    let mapping: CanvasMapping

    @State private var hoverLocation: CGPoint?

    private var settings: MaskEditingState { session.maskEditing }

    var body: some View {
        Canvas { context, _ in
            guard let hoverLocation else { return }
            let radius = settings.brushRadius / 100 * mapping.longEdge
            context.strokeGuide(circle(at: hoverLocation, radius: radius))
            let core = radius * (1 - 0.5 * settings.brushFeather / 100)
            if settings.brushFeather > 0 {
                context.strokeGuide(circle(at: hoverLocation, radius: core), dashed: true)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(MaskCanvasOverlay.space))
                .onChanged { value in
                    hoverLocation = value.location
                    let point = mapping.normalized(value.location)
                    if settings.isPainting {
                        session.continueBrushStroke(to: point)
                    } else {
                        session.beginBrushStroke(at: point)
                    }
                }
                .onEnded { _ in
                    let action =
                        settings.isErasing
                        ? String(localized: "Erase Mask", bundle: .module)
                        : String(localized: "Paint Mask", bundle: .module)
                    session.endBrushStroke(actionName: action)
                }
        )
        .onContinuousHover(coordinateSpace: .named(MaskCanvasOverlay.space)) { phase in
            switch phase {
            case .active(let location): hoverLocation = location
            case .ended: hoverLocation = nil
            }
        }
        .pointerStyle(.rectSelection)  // crosshair; the circle shows the brush size
        .accessibilityLabel(
            settings.isErasing
                ? String(localized: "Erase the mask by dragging over the photo", bundle: .module)
                : String(localized: "Paint the mask by dragging over the photo", bundle: .module))
    }

    private func circle(at center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }
}
