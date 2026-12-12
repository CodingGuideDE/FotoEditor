import CoreImage
import DesignSystem
import SwiftUI

/// The "before" half of the split (DESIGN_GUIDELINES.md §2.1): a second canvas with the
/// unadjusted photo, same zoom and pan as the edited one below it, cut off at the line.
struct CompareBeforeLayer: View {
    let image: CIImage
    let viewport: CanvasViewport
    /// Position of the line, 0…1 of the canvas width.
    let split: Double

    var body: some View {
        ImageCanvas(image: image, viewport: viewport)
            .mask(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle().frame(width: proxy.size.width * split)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The line between before and after with its round grip, and the two labels. Only the grip area
/// takes the pointer, so dragging elsewhere still pans the photo.
struct CompareSplitHandle: View {
    @Binding var split: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let x = proxy.size.width * split
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Color.compareLine)
                    .frame(width: DS.Size.compareLineWidth, height: proxy.size.height)
                    .shadow(color: .black.opacity(0.5), radius: 4)
                    .offset(x: x - DS.Size.compareLineWidth / 2)
                    .allowsHitTesting(false)
                Image(systemName: "arrow.left.and.right")
                    .font(.captionText.weight(.semibold))
                    .frame(width: DS.Size.compareHandle, height: DS.Size.compareHandle)
                    .glassEffect(.regular, in: Circle())
                    .overlay { Circle().strokeBorder(Color.compareLine, lineWidth: DS.Size.compareLineWidth) }
                    .offset(x: x - DS.Size.compareHandle / 2, y: (proxy.size.height - DS.Size.compareHandle) / 2)
                    .allowsHitTesting(false)
                // The grab area: the full height around the line.
                Color.clear
                    .frame(width: DS.Size.compareHitWidth, height: proxy.size.height)
                    .contentShape(Rectangle())
                    .offset(x: x - DS.Size.compareHitWidth / 2)
                    .pointerStyle(.columnResize)
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                            .onChanged { gesture in
                                guard proxy.size.width > 0 else { return }
                                split = Self.clamped(gesture.location.x / proxy.size.width)
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel(String(localized: "Before/After Line", bundle: .module))
                    .accessibilityValue(split.formatted(.percent.precision(.fractionLength(0))))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: split = Self.clamped(split + DS.Motion.compareSplitStep)
                        case .decrement: split = Self.clamped(split - DS.Motion.compareSplitStep)
                        @unknown default: break
                        }
                    }
            }
            .coordinateSpace(.named(Self.space))
        }
        .overlay(alignment: .topLeading) { label(String(localized: "Before", bundle: .module)) }
        .overlay(alignment: .topTrailing) { label(String(localized: "After", bundle: .module)) }
        .transition(.opacity)
    }

    private static let space = "compareSplit"

    private static func clamped(_ value: Double) -> Double {
        min(max(value, DS.Motion.compareSplitRange.lowerBound), DS.Motion.compareSplitRange.upperBound)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.captionText.weight(.semibold))
            .padding(.horizontal, DS.Spacing.s)
            .padding(.vertical, DS.Spacing.xxs)
            .glassEffect(.regular, in: Capsule())
            .padding(DS.Spacing.m)
            .allowsHitTesting(false)
    }
}
