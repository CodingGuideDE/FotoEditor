import DesignSystem
import SwiftUI

/// Zoom capsule at the bottom of the canvas (DESIGN_GUIDELINES.md §2.1 "Canvas-Controls"):
/// zoom out, current zoom (click = fit) and zoom in, in Liquid Glass. It fades out 2 s after the
/// pointer stopped moving over the canvas and stays while the pointer is on it.
struct ZoomControls: View {
    @Bindable var session: EditorSession
    /// Changes whenever the pointer moves over the canvas.
    let activity: Int

    @State private var isVisible = true
    @State private var isHovered = false

    private static let hideDelay = Duration.seconds(2)

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            button(
                String(localized: "Zoom Out", bundle: .module), shortcut: "⌘−", systemImage: "minus.magnifyingglass",
                disabled: session.viewport.isFit
            ) { session.zoomOut() }

            Button {
                session.zoomToFit()
            } label: {
                Text(session.zoomPercent.rounded().formatted(.number.precision(.fractionLength(0))) + " %")
                    .font(.controlValue)
                    .frame(minWidth: DS.Size.zoomLabelWidth)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Fit in Window (⌘0)", bundle: .module))
            .accessibilityLabel(String(localized: "Fit in Window", bundle: .module))
            .accessibilityValue(Text(session.zoomPercent.rounded().formatted() + " %"))

            button(
                String(localized: "Zoom In", bundle: .module), shortcut: "⌘+", systemImage: "plus.magnifyingglass",
                disabled: false
            ) { session.zoomIn() }
        }
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, DS.Spacing.xs)
        .glassEffect(.regular, in: Capsule())
        .padding(.bottom, DS.Spacing.l)
        .onHover { isHovered = $0 }
        .opacity(isVisible || isHovered ? 1 : 0)
        .animation(DS.Motion.standard, value: isVisible || isHovered)
        .task(id: activity) {
            isVisible = true
            try? await Task.sleep(for: Self.hideDelay)
            guard !Task.isCancelled else { return }
            isVisible = false
        }
    }

    private func button(
        _ title: String, shortcut: String, systemImage: String, disabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: DS.Size.maskHandleHitArea, height: DS.Size.maskHandleHitArea)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help("\(title) (\(shortcut))")
        .accessibilityLabel(title)
    }
}

/// In tools without their own canvas interaction: drag pans the zoomed photo, double-click
/// switches between fit and 100 % at the clicked point (PRODUCT_SPEC.md §9).
struct ZoomPanLayer: View {
    @Bindable var session: EditorSession

    @State private var lastTranslation: CGSize?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        let last = lastTranslation ?? .zero
                        session.pan(
                            by: CGSize(
                                width: value.translation.width - last.width,
                                height: value.translation.height - last.height))
                        lastTranslation = value.translation
                    }
                    .onEnded { _ in lastTranslation = nil }
            )
            .onTapGesture(count: 2) { location in
                session.toggleZoom(at: location)
            }
            .pointerStyle(session.viewport.isFit ? .default : .grabIdle)
    }
}
