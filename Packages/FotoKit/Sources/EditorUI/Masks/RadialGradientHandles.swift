import DesignSystem
import EditModel
import SwiftUI

/// Radial gradient on the canvas: the outer ellipse (no effect beyond it), a dashed inner
/// ellipse where the soft edge starts, handles for center, both radii and rotation.
struct RadialGradientHandles: View {
    @Bindable var session: EditorSession
    let maskID: UUID
    let gradient: RadialGradientMask
    let mapping: CanvasMapping

    @State private var dragOrigin: RadialGradientMask?

    // Geometry in view points. The x axis of the ellipse points right at 0°; rotation is
    // clockwise on screen (y down), matching MaskRenderer.
    private var center: CGPoint { mapping.viewPoint(gradient.center) }
    private var radiusX: CGFloat { gradient.radiusX * mapping.imageRect.width }
    private var radiusY: CGFloat { gradient.radiusY * mapping.imageRect.height }
    /// On screen the ellipse turns with the straightened photo.
    private var angle: CGFloat { (gradient.rotationDegrees + mapping.straightenDegrees) * .pi / 180 }
    private var axisX: CGVector { CGVector(dx: cos(angle), dy: sin(angle)) }
    private var axisY: CGVector { CGVector(dx: -sin(angle), dy: cos(angle)) }

    private func point(along axis: CGVector, _ distance: CGFloat) -> CGPoint {
        CGPoint(x: center.x + axis.dx * distance, y: center.y + axis.dy * distance)
    }

    var body: some View {
        ZStack {
            Canvas { context, _ in
                context.clip(to: Path(mapping.visibleRect))
                context.strokeGuide(ellipse(scale: 1))
                let inner = 1 - min(max(gradient.feather, 0), 100) / 100
                if inner > 0.01 && inner < 0.99 {
                    context.strokeGuide(ellipse(scale: inner), dashed: true)
                }
                var stem = Path()
                stem.move(to: point(along: axisY, -radiusY))
                stem.addLine(to: rotationHandle)
                context.strokeGuide(stem, dashed: true)
            }
            .allowsHitTesting(false)

            MaskHandle(
                position: center, accessibilityLabel: String(localized: "Move gradient", bundle: .module),
                onDrag: translate, onEnd: finish)
            ForEach([CGFloat(1), -1], id: \.self) { side in
                MaskHandle(
                    position: point(along: axisX, side * radiusX),
                    accessibilityLabel: String(localized: "Gradient width", bundle: .module),
                    onDrag: { resize(\.radiusX, axis: axisX, extent: mapping.imageRect.width, to: $0.location) },
                    onEnd: finish)
                MaskHandle(
                    position: point(along: axisY, side * radiusY),
                    accessibilityLabel: String(localized: "Gradient height", bundle: .module),
                    onDrag: { resize(\.radiusY, axis: axisY, extent: mapping.imageRect.height, to: $0.location) },
                    onEnd: finish)
            }
            MaskHandle(
                position: rotationHandle, accessibilityLabel: String(localized: "Rotate gradient", bundle: .module),
                onDrag: { rotate(to: $0.location) }, onEnd: finish)
        }
    }

    private var rotationHandle: CGPoint {
        point(along: axisY, -(radiusY + DS.Size.maskRotationHandleOffset))
    }

    private func ellipse(scale: CGFloat) -> Path {
        Path(
            ellipseIn: CGRect(
                x: -radiusX * scale, y: -radiusY * scale, width: 2 * radiusX * scale, height: 2 * radiusY * scale)
        )
        .applying(
            CGAffineTransform(rotationAngle: angle).concatenating(
                CGAffineTransform(translationX: center.x, y: center.y)))
    }

    // MARK: Gestures

    private func translate(_ value: DragGesture.Value) {
        begin()
        guard let origin = dragOrigin else { return }
        let delta = mapping.normalizedDelta(value.translation)
        update { gradient in
            gradient.center = NormalizedPoint(x: origin.center.x + delta.dx, y: origin.center.y + delta.dy)
        }
    }

    /// Projects the pointer onto the ellipse axis, so the handle follows the mouse along it.
    private func resize(
        _ keyPath: WritableKeyPath<RadialGradientMask, Double>, axis: CGVector, extent: CGFloat, to location: CGPoint
    ) {
        begin()
        let projected = abs((location.x - center.x) * axis.dx + (location.y - center.y) * axis.dy)
        // Keep at least one handle hit area so the ellipse cannot collapse under the center handle.
        let minimum = DS.Size.maskHandleHitArea / extent
        update { $0[keyPath: keyPath] = max(projected / extent, minimum) }
    }

    /// The rotation handle sits above the ellipse (−y axis), so its angle is 90° behind the x axis.
    private func rotate(to location: CGPoint) {
        begin()
        var degrees = atan2(location.y - center.y, location.x - center.x) * 180 / .pi + 90 - mapping.straightenDegrees
        degrees = (degrees + 180).truncatingRemainder(dividingBy: 360)
        if degrees < 0 { degrees += 360 }
        degrees -= 180
        update { $0.rotationDegrees = degrees }
    }

    private func update(_ change: (inout RadialGradientMask) -> Void) {
        session.updateShape(of: maskID) { kind in
            guard case .radialGradient(var gradient) = kind else { return }
            change(&gradient)
            kind = .radialGradient(gradient)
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
