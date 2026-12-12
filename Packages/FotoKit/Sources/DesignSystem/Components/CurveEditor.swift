import SwiftUI

/// Square point editor for a curve (DESIGN_GUIDELINES.md §4): click to add a point, drag a
/// point to move it, double-click a point to remove it.
///
/// The component knows nothing about the curve model. It draws the curve from precomputed
/// `samples` and reports edits in normalized coordinates (x and y 0…1, y pointing up); the
/// caller applies its own rules (neighbors, end points, limits).
public struct CurveEditor: View {
    /// The neutral line drawn behind the curve.
    public enum Reference: Sendable {
        case diagonal
        case horizontal(Double)
    }

    private let samples: [Double]
    private let points: [CGPoint]
    private let tint: Color
    private let spectrum: [Color]
    private let histogram: [Double]
    private let reference: Reference
    private let accessibilityLabel: String
    private let onAdd: (CGPoint) -> Int?
    private let onMove: (Int, CGPoint) -> Void
    private let onEnd: () -> Void
    private let onRemove: (Int) -> Void

    @State private var draggedIndex: Int?

    /// - Parameters:
    ///   - samples: Curve values at evenly spaced x from 0 to 1.
    ///   - points: Control points, normalized, sorted by x.
    ///   - spectrum: Colors along x shown faintly behind the plot (empty for none).
    ///   - histogram: Bin heights (0…1) of the photo, drawn faintly behind the curve (empty for none).
    ///   - onAdd: Adds a point at a location and returns its index, or `nil` if not possible.
    public init(
        samples: [Double], points: [CGPoint], tint: Color, spectrum: [Color] = [], histogram: [Double] = [],
        reference: Reference,
        accessibilityLabel: String,
        onAdd: @escaping (CGPoint) -> Int?, onMove: @escaping (Int, CGPoint) -> Void,
        onEnd: @escaping () -> Void, onRemove: @escaping (Int) -> Void
    ) {
        self.samples = samples
        self.points = points
        self.tint = tint
        self.spectrum = spectrum
        self.histogram = histogram
        self.reference = reference
        self.accessibilityLabel = accessibilityLabel
        self.onAdd = onAdd
        self.onMove = onMove
        self.onEnd = onEnd
        self.onRemove = onRemove
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Canvas { context, size in
                draw(in: &context, size: size)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(size: size))
            .simultaneousGesture(
                SpatialTapGesture(count: 2).onEnded { value in
                    if let index = hitPoint(at: value.location, size: size) { onRemove(index) }
                }
            )
        }
        // Fixed height, not `aspectRatio(1)`: in the scrolling inspector a height that follows the
        // width lets a classic scroll bar show and hide endlessly (layout loop crash). See
        // DS.Size.presetThumbnailHeight.
        .frame(maxWidth: .infinity)
        .frame(height: DS.Size.curveEditorHeight)
        .background(Color.curveBackground, in: RoundedRectangle(cornerRadius: DS.Radius.small))
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small))
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: Interaction

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if draggedIndex == nil {
                    draggedIndex =
                        hitPoint(at: value.startLocation, size: size)
                        ?? onAdd(normalized(value.startLocation, size: size))
                }
                if let draggedIndex, value.translation != .zero {
                    onMove(draggedIndex, normalized(value.location, size: size))
                }
            }
            .onEnded { _ in
                if draggedIndex != nil { onEnd() }
                draggedIndex = nil
            }
    }

    private func hitPoint(at location: CGPoint, size: CGSize) -> Int? {
        let radius = DS.Size.curveHitRadius
        let candidates = points.indices.map { index in
            (
                index,
                hypot(
                    position(of: points[index], size: size).x - location.x,
                    position(of: points[index], size: size).y - location.y)
            )
        }
        return candidates.filter { $0.1 <= radius }.min { $0.1 < $1.1 }?.0
    }

    private func normalized(_ location: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(
            x: min(max(location.x / max(size.width, 1), 0), 1),
            y: min(max(1 - location.y / max(size.height, 1), 0), 1))
    }

    private func position(of point: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        if !spectrum.isEmpty {
            context.opacity = Color.curveSpectrumOpacity
            context.fill(
                Path(bounds),
                with: .linearGradient(
                    Gradient(colors: spectrum), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            context.opacity = 1
        }

        if !histogram.isEmpty {
            context.fill(HistogramView.area(histogram, size: size), with: .color(.curveHistogram))
        }

        var grid = Path()
        for step in 1..<4 {
            let fraction = CGFloat(step) / 4
            grid.move(to: CGPoint(x: fraction * size.width, y: 0))
            grid.addLine(to: CGPoint(x: fraction * size.width, y: size.height))
            grid.move(to: CGPoint(x: 0, y: fraction * size.height))
            grid.addLine(to: CGPoint(x: size.width, y: fraction * size.height))
        }
        context.stroke(grid, with: .color(.curveGrid), lineWidth: DS.Size.curveGridWidth)

        var neutral = Path()
        switch reference {
        case .diagonal:
            neutral.move(to: CGPoint(x: 0, y: size.height))
            neutral.addLine(to: CGPoint(x: size.width, y: 0))
        case .horizontal(let level):
            let y = (1 - level) * size.height
            neutral.move(to: CGPoint(x: 0, y: y))
            neutral.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(
            neutral, with: .color(.curveReference),
            style: StrokeStyle(lineWidth: DS.Size.curveGridWidth, dash: DS.Size.curveReferenceDash))

        if samples.count > 1 {
            var curve = Path()
            for (index, value) in samples.enumerated() {
                let x = CGFloat(index) / CGFloat(samples.count - 1) * size.width
                let y = (1 - min(max(value, 0), 1)) * size.height
                if index == 0 { curve.move(to: CGPoint(x: x, y: y)) } else { curve.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(curve, with: .color(tint), lineWidth: DS.Size.curveLineWidth)
        }

        let diameter = DS.Size.curvePoint
        for (index, point) in points.enumerated() {
            let center = position(of: point, size: size)
            let rect = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
            let marker = Path(ellipseIn: rect)
            if index == draggedIndex {
                context.fill(marker, with: .color(tint))
            } else {
                context.fill(marker, with: .color(.canvasBackground))
                context.stroke(marker, with: .color(tint), lineWidth: DS.Size.curveLineWidth)
            }
        }
    }
}

#Preview {
    CurveEditor(
        samples: (0...64).map { x in
            let t = Double(x) / 64; return t + 0.1 * sin(t * .pi * 2)
        },
        points: [CGPoint(x: 0, y: 0), CGPoint(x: 0.3, y: 0.38), CGPoint(x: 0.7, y: 0.62), CGPoint(x: 1, y: 1)],
        tint: .curveTone, reference: .diagonal, accessibilityLabel: "RGB curve",
        onAdd: { _ in nil }, onMove: { _, _ in }, onEnd: {}, onRemove: { _ in }
    )
    .frame(width: 260)
    .padding()
    .background(Color.panelBackground)
}
