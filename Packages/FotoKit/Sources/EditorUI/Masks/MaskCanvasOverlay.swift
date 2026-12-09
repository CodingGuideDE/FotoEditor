import DesignSystem
import EditModel
import SwiftUI

/// Handles and painting for the selected mask, drawn over the canvas (DESIGN_GUIDELINES.md §5:
/// "Die aktive Maske ist auf dem Canvas mit Handles sichtbar").
struct MaskCanvasOverlay: View {
    @Bindable var session: EditorSession
    /// Pixel size of the photo shown by the canvas.
    let imageSize: CGSize

    var body: some View {
        GeometryReader { proxy in
            if let mapping = CanvasMapping(
                imageSize: imageSize, crop: session.recipe.geometry.crop,
                straighten: session.recipe.geometry.straighten, viewport: session.viewport,
                viewSize: proxy.size),
                let mask = session.selectedMask, let component = mask.components.first
            {
                switch component.kind {
                case .linearGradient(let gradient):
                    LinearGradientHandles(session: session, maskID: mask.id, gradient: gradient, mapping: mapping)
                case .radialGradient(let gradient):
                    RadialGradientHandles(session: session, maskID: mask.id, gradient: gradient, mapping: mapping)
                case .brush:
                    BrushCanvasLayer(session: session, mapping: mapping)
                case .lasso(let lasso):
                    LassoCanvasLayer(session: session, maskID: mask.id, lasso: lasso, mapping: mapping)
                case .subject(let subject):
                    SubjectCanvasLayer(session: session, maskID: mask.id, subject: subject, mapping: mapping)
                case .object(let object):
                    ObjectCanvasLayer(session: session, maskID: mask.id, object: object, mapping: mapping)
                }
            }
        }
        .coordinateSpace(name: MaskCanvasOverlay.space)
    }

    static let space = "maskCanvas"
}

// MARK: - Shared pieces

/// A round, draggable handle. Its hit area meets the 24 pt minimum (DESIGN_GUIDELINES.md §3.3).
struct MaskHandle: View {
    let position: CGPoint
    let accessibilityLabel: String
    let onDrag: (DragGesture.Value) -> Void
    let onEnd: () -> Void

    var body: some View {
        Circle()
            .fill(Color.maskHandle)
            .shadow(color: .maskGuideShadow, radius: 2)
            .frame(width: DS.Size.maskHandle, height: DS.Size.maskHandle)
            .frame(width: DS.Size.maskHandleHitArea, height: DS.Size.maskHandleHitArea)
            .contentShape(Circle())
            .position(position)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(MaskCanvasOverlay.space))
                    .onChanged(onDrag)
                    .onEnded { _ in onEnd() }
            )
            .pointerStyle(.grabIdle)
            .accessibilityLabel(accessibilityLabel)
    }
}

extension GraphicsContext {
    /// Guide line that stays readable on bright and dark photos: shadow first, then the line.
    func strokeGuide(_ path: Path, dashed: Bool = false) {
        let style = StrokeStyle(lineWidth: DS.Size.maskGuideLine, dash: dashed ? DS.Size.maskGuideDash : [])
        var shadow = self
        shadow.addFilter(.blur(radius: 1.5))
        shadow.stroke(path, with: .color(.maskGuideShadow), style: style)
        stroke(path, with: .color(.maskGuide), style: style)
    }
}
