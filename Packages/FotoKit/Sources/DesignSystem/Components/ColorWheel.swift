import AppKit
import SwiftUI

/// A color wheel (DESIGN_GUIDELINES.md §4.3): the angle of the point is the hue, its distance
/// from the center the saturation. Dragging places the point (⌥ moves it at 1/10 speed),
/// double-click resets, arrow keys change the saturation (⇧ for ×10).
///
/// Hue is in degrees, 0 = red, counter-clockwise like a standard color wheel; saturation is 0…100.
public struct ColorWheel: View {
    private let title: String
    @Binding private var hue: Double
    @Binding private var saturation: Double
    private let valueDescription: (Double, Double) -> String
    private let onEditingChanged: (Bool) -> Void

    @State private var dragStart: (hue: Double, saturation: Double, location: CGPoint)?

    private let diameter = DS.Size.colorWheel
    private let handleSize = DS.Size.colorWheelHandle
    private var radius: CGFloat { diameter / 2 }

    /// - Parameter valueDescription: Localized text for hue and saturation (VoiceOver, tooltip).
    public init(
        _ title: String, hue: Binding<Double>, saturation: Binding<Double>,
        valueDescription: @escaping (_ hue: Double, _ saturation: Double) -> String,
        onEditingChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.title = title
        self._hue = hue
        self._saturation = saturation
        self.valueDescription = valueDescription
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        ZStack {
            disc
            handle
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(dragGesture)
        .onTapGesture(count: 2, perform: reset)
        .focusable()
        .focusedValue(\.usesArrowKeys, true)
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in
            let multiplier = press.modifiers.contains(.shift) ? 10.0 : 1.0
            switch press.key {
            case .upArrow, .rightArrow: commit(hue: hue, saturation: saturation + multiplier)
            default: commit(hue: hue, saturation: saturation - multiplier)
            }
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(valueDescription(hue, saturation))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: commit(hue: hue, saturation: saturation + 10)
            case .decrement: commit(hue: hue, saturation: saturation - 10)
            @unknown default: break
            }
        }
        .help("\(title): \(valueDescription(hue, saturation))")
    }

    // MARK: Drawing

    private var disc: some View {
        // AngularGradient runs clockwise from the trailing edge; the hues are listed in reverse
        // so they run counter-clockwise (red right, green upper left, blue lower left).
        let hues = stride(from: 360.0, through: 0, by: -30).map { Color.wheelHue($0) }
        return ZStack {
            Circle().fill(AngularGradient(colors: hues, center: .center))
            Circle().fill(
                RadialGradient(
                    colors: [Color.colorWheelCenter, Color.colorWheelCenter.opacity(0)],
                    center: .center, startRadius: 0, endRadius: radius))
            Path { path in
                path.move(to: CGPoint(x: radius, y: 0))
                path.addLine(to: CGPoint(x: radius, y: diameter))
                path.move(to: CGPoint(x: 0, y: radius))
                path.addLine(to: CGPoint(x: diameter, y: radius))
            }
            .stroke(Color.colorWheelGuide, lineWidth: 1)
        }
        .clipShape(Circle())
    }

    private var handle: some View {
        let point = position(hue: hue, saturation: saturation)
        return Circle()
            .fill(Color.wheelHue(hue, saturation: saturation / 100))
            .overlay(Circle().strokeBorder(Color.colorWheelHandle, lineWidth: 2))
            .shadow(color: .colorWheelHandleShadow, radius: 1.5, y: 0.5)
            .frame(width: handleSize, height: handleSize)
            .position(point)
    }

    /// Point in the wheel's coordinate space (origin top left) for hue and saturation.
    private func position(hue: Double, saturation: Double) -> CGPoint {
        let angle = hue * .pi / 180
        let distance = CGFloat(saturation / 100) * (radius - handleSize / 2)
        return CGPoint(x: radius + distance * cos(angle), y: radius - distance * sin(angle))
    }

    /// Hue and saturation for a point in the wheel's coordinate space.
    private func values(at point: CGPoint) -> (hue: Double, saturation: Double) {
        let dx = Double(point.x - radius)
        let dy = Double(radius - point.y)
        let distance = (dx * dx + dy * dy).squareRoot()
        let newSaturation = min(distance / Double(radius - handleSize / 2), 1) * 100
        guard distance > 0.5 else { return (hue, 0) }
        var degrees = atan2(dy, dx) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        return (degrees, newSaturation)
    }

    // MARK: Interaction

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                if dragStart == nil {
                    dragStart = (hue, saturation, gesture.startLocation)
                    onEditingChanged(true)
                    // A click places the point directly; ⌥ keeps it and only moves relatively.
                    if !NSEvent.modifierFlags.contains(.option) {
                        apply(values(at: gesture.startLocation))
                        dragStart = (hue, saturation, gesture.startLocation)
                    }
                }
                guard let start = dragStart else { return }
                let fine = NSEvent.modifierFlags.contains(.option) ? 0.1 : 1.0
                let origin = position(hue: start.hue, saturation: start.saturation)
                let target = CGPoint(
                    x: origin.x + (gesture.location.x - start.location.x) * fine,
                    y: origin.y + (gesture.location.y - start.location.y) * fine)
                apply(values(at: target))
            }
            .onEnded { _ in
                dragStart = nil
                onEditingChanged(false)
            }
    }

    private func apply(_ newValues: (hue: Double, saturation: Double)) {
        let roundedHue = newValues.hue.rounded().truncatingRemainder(dividingBy: 360)
        let roundedSaturation = newValues.saturation.rounded()
        if roundedHue != hue { hue = roundedHue }
        if roundedSaturation != saturation { saturation = roundedSaturation }
    }

    /// Applies a discrete change (keyboard, accessibility, reset) as its own editing step.
    private func commit(hue newHue: Double, saturation newSaturation: Double) {
        let clamped = min(max(newSaturation, 0), 100)
        guard newHue != hue || clamped != saturation else { return }
        onEditingChanged(true)
        hue = newHue
        saturation = clamped
        onEditingChanged(false)
    }

    private func reset() {
        commit(hue: 0, saturation: 0)
    }
}

#Preview {
    @Previewable @State var hue = 210.0
    @Previewable @State var saturation = 40.0
    ColorWheel("Shadows", hue: $hue, saturation: $saturation) { "\(Int($0))°, \(Int($1))" }
        .padding(DS.Spacing.l)
        .background(Color.panelBackground)
        .preferredColorScheme(.dark)
}
