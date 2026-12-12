import DesignSystem
import EditModel
import SwiftUI

/// Linear gradient on the canvas: a solid line where the effect is full (start) and a dashed
/// line where it ends. Dragging an end point rotates the gradient and changes its softness;
/// dragging the middle moves it.
struct LinearGradientHandles: View {
    @Bindable var session: EditorSession
    let maskID: UUID
    let gradient: LinearGradientMask
    let mapping: CanvasMapping

    @State private var dragOrigin: LinearGradientMask?

    var body: some View {
        let start = mapping.viewPoint(gradient.start)
        let end = mapping.viewPoint(gradient.end)
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        ZStack {
            Canvas { context, _ in
                context.clip(to: Path(mapping.visibleRect))
                context.strokeGuide(perpendicularLine(through: start, start: start, end: end))
                context.strokeGuide(perpendicularLine(through: end, start: start, end: end), dashed: true)
                var axis = Path()
                axis.move(to: start)
                axis.addLine(to: end)
                context.strokeGuide(axis, dashed: true)
            }
            .allowsHitTesting(false)

            MaskHandle(
                position: start, accessibilityLabel: String(localized: "Gradient start", bundle: .module),
                onDrag: { value in move(\.start, to: value.location) }, onEnd: finish)
            MaskHandle(
                position: end, accessibilityLabel: String(localized: "Gradient end", bundle: .module),
                onDrag: { value in move(\.end, to: value.location) }, onEnd: finish)
            MaskHandle(
                position: middle, accessibilityLabel: String(localized: "Move gradient", bundle: .module),
                onDrag: translate, onEnd: finish)
        }
    }

    /// A line through `point`, perpendicular to start → end, long enough to cross the image.
    private func perpendicularLine(through point: CGPoint, start: CGPoint, end: CGPoint) -> Path {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = max(hypot(dx, dy), 0.001)
        let reach = hypot(mapping.frameRect.width, mapping.frameRect.height)
        let direction = CGVector(dx: -dy / length * reach, dy: dx / length * reach)
        var path = Path()
        path.move(to: CGPoint(x: point.x - direction.dx, y: point.y - direction.dy))
        path.addLine(to: CGPoint(x: point.x + direction.dx, y: point.y + direction.dy))
        return path
    }

    private func move(_ keyPath: WritableKeyPath<LinearGradientMask, NormalizedPoint>, to location: CGPoint) {
        begin()
        let point = mapping.normalized(location)
        session.updateShape(of: maskID) { kind in
            guard case .linearGradient(var gradient) = kind else { return }
            gradient[keyPath: keyPath] = point
            kind = .linearGradient(gradient)
        }
    }

    private func translate(_ value: DragGesture.Value) {
        begin()
        guard let origin = dragOrigin else { return }
        let delta = mapping.normalizedDelta(value.translation)
        session.updateShape(of: maskID) { kind in
            var moved = origin
            moved.start.x += delta.dx
            moved.start.y += delta.dy
            moved.end.x += delta.dx
            moved.end.y += delta.dy
            kind = .linearGradient(moved)
        }
    }

    private func begin() {
        guard dragOrigin == nil else { return }
        dragOrigin = gradient
        session.beginInteraction()
    }

    private func finish() {
        dragOrigin = nil
        session.endInteraction(actionName: String(localized: "Adjust Gradient", bundle: .module))
    }
}
