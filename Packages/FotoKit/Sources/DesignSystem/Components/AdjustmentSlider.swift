import AppKit
import SwiftUI

/// The core editing control (DESIGN_GUIDELINES.md §4.1).
///
/// Label and value on top, thin track below, filled from the neutral point to the value.
/// Dragging anywhere in the row changes the value relatively; ⌥ drags at 1/10 speed;
/// double-click resets; arrow keys step (⇧ for ×10). Crossing the neutral point snaps
/// briefly and gives haptic feedback.
public struct AdjustmentSlider: View {
    public enum TrackStyle: Sendable {
        case standard
        case gradient([Color])
    }

    private let title: String
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let neutral: Double
    private let step: Double
    private let format: (Double) -> String
    private let trackStyle: TrackStyle
    private let onEditingChanged: (Bool) -> Void

    @State private var dragStartValue: Double?
    @State private var trackWidth: CGFloat = 1

    public init(
        _ title: String,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        neutral: Double = 0,
        step: Double = 1,
        trackStyle: TrackStyle = .standard,
        format: @escaping (Double) -> String,
        onEditingChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.title = title
        self._value = value
        self.range = range
        self.neutral = neutral
        self.step = step
        self.trackStyle = trackStyle
        self.format = format
        self.onEditingChanged = onEditingChanged
    }

    private var span: Double { range.upperBound - range.lowerBound }
    private var isModified: Bool { value != neutral }

    public var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(spacing: DS.Spacing.xs) {
                // Marks a changed value at a glance, also in long panels (DESIGN_GUIDELINES.md §4.1).
                Circle()
                    .fill(Color.modifiedIndicator)
                    .frame(width: DS.Size.sliderModifiedDot, height: DS.Size.sliderModifiedDot)
                    .opacity(isModified ? 1 : 0)
                    .animation(DS.Motion.standard, value: isModified)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.controlLabel)
                    .foregroundStyle(isModified ? Color.textPrimary : Color.textSecondary)
                Spacer()
                Text(format(value))
                    .font(.controlValue)
                    .foregroundStyle(isModified ? Color.textPrimary : Color.textSecondary)
            }
            track
        }
        .padding(.vertical, DS.Spacing.xxs)
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .onTapGesture(count: 2, perform: reset)
        .focusable()
        .focusedValue(\.usesArrowKeys, true)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            let multiplier = press.modifiers.contains(.shift) ? 10.0 : 1.0
            let direction = press.key == .rightArrow ? 1.0 : -1.0
            commit(value + direction * step * multiplier)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: commit(value + step * 10)
            case .decrement: commit(value - step * 10)
            @unknown default: break
            }
        }
    }

    // MARK: Track

    private var track: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let valueX = position(of: value, width: width)
            let neutralX = position(of: neutral, width: width)
            ZStack(alignment: .leading) {
                trackBackground
                    .frame(height: DS.Size.sliderTrackHeight)
                    .clipShape(Capsule())
                if case .standard = trackStyle {
                    Rectangle()
                        .fill(Color.sliderFill)
                        .frame(width: abs(valueX - neutralX), height: DS.Size.sliderTrackHeight)
                        .offset(x: min(valueX, neutralX))
                }
                Circle()
                    .fill(Color.sliderKnob)
                    .shadow(color: .black.opacity(0.4), radius: 1.5, y: 0.5)
                    .frame(width: DS.Size.sliderKnob, height: DS.Size.sliderKnob)
                    // Grows while dragged, so the hand sees it has the knob.
                    .scaleEffect(dragStartValue == nil ? 1 : DS.Motion.sliderKnobDragScale)
                    .animation(DS.Motion.standard, value: dragStartValue == nil)
                    .offset(x: valueX - DS.Size.sliderKnob / 2)
            }
            .frame(maxHeight: .infinity)
            .onAppear { trackWidth = width }
            .onChange(of: width) { _, newWidth in trackWidth = newWidth }
        }
        // The grab area is `sliderHitHeight` tall around the thin track and the knob. The negative
        // padding keeps the layout as tall as the visible knob, so the larger area reaches into the
        // spacing around the slider instead of pushing the panels apart.
        .frame(height: DS.Size.sliderHitHeight)
        .contentShape(Rectangle())
        .padding(.vertical, -(DS.Size.sliderHitHeight - DS.Size.sliderKnob) / 2)
        .pointerStyle(dragStartValue == nil ? .grabIdle : .grabActive)
    }

    @ViewBuilder
    private var trackBackground: some View {
        switch trackStyle {
        case .standard:
            Color.sliderTrack
        case .gradient(let colors):
            LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing).opacity(0.8)
        }
    }

    private func position(of value: Double, width: CGFloat) -> CGFloat {
        CGFloat((value - range.lowerBound) / span) * width
    }

    // MARK: Interaction

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { gesture in
                if dragStartValue == nil {
                    dragStartValue = value
                    onEditingChanged(true)
                }
                guard let start = dragStartValue else { return }
                let fine = NSEvent.modifierFlags.contains(.option) ? 0.1 : 1.0
                let delta = Double(gesture.translation.width / max(trackWidth, 1)) * span * fine
                update(to: start + delta)
            }
            .onEnded { _ in
                dragStartValue = nil
                onEditingChanged(false)
            }
    }

    /// Applies a value during a drag: rounds to step, snaps near neutral, haptic on crossing.
    private func update(to raw: Double) {
        var newValue = (min(max(raw, range.lowerBound), range.upperBound) / step).rounded() * step
        if abs(newValue - neutral) < span * 0.01 {
            newValue = neutral
        }
        let crossedNeutral = (value - neutral) * (newValue - neutral) < 0 || (newValue == neutral && value != neutral)
        if crossedNeutral {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        if newValue != value {
            value = newValue
        }
    }

    /// Applies a discrete change (keyboard, accessibility, reset) as its own editing step.
    private func commit(_ newValue: Double) {
        let clamped = min(max(newValue, range.lowerBound), range.upperBound)
        guard clamped != value else { return }
        onEditingChanged(true)
        value = clamped
        onEditingChanged(false)
    }

    private func reset() {
        commit(neutral)
    }
}

#Preview {
    @Previewable @State var exposure = 0.35
    @Previewable @State var contrast = 0.0
    @Previewable @State var temperature = -20.0
    VStack(spacing: DS.Spacing.m) {
        AdjustmentSlider("Exposure", value: $exposure, in: -5...5, step: 0.01) { String(format: "%+.2f", $0) }
        AdjustmentSlider("Contrast", value: $contrast, in: -100...100) { String(format: "%+.0f", $0) }
        AdjustmentSlider(
            "Temperature", value: $temperature, in: -100...100, trackStyle: .gradient(Color.temperatureTrack)
        ) {
            String(format: "%+.0f", $0)
        }
    }
    .padding(DS.Spacing.l)
    .frame(width: DS.Size.inspectorWidth)
    .background(Color.panelBackground)
    .preferredColorScheme(.dark)
}
