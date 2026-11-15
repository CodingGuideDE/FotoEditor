import AppKit
import DesignSystem
import SwiftUI

/// The editor screen: canvas on the left, inspector on the right (DESIGN_GUIDELINES.md §2.1).
public struct EditorView: View {
    @Bindable private var session: EditorSession
    private let onClose: () -> Void

    @Environment(\.undoManager) private var undoManager
    @State private var compareKeyMonitor: Any?

    public init(session: EditorSession, onClose: @escaping () -> Void) {
        self.session = session
        self.onClose = onClose
    }

    public var body: some View {
        HStack(spacing: 0) {
            canvas
            Divider()
            InspectorView(session: session)
        }
        .preferredColorScheme(.dark)
        .navigationTitle(session.fileName)
        .toolbar { toolbarContent }
        .focusedSceneValue(session)
        .task(id: session.url) { await session.load() }
        .onAppear {
            session.undoManager = undoManager
            installCompareKeyMonitor()
        }
        .onChange(of: undoManager) { _, newValue in session.undoManager = newValue }
        .onDisappear(perform: removeCompareKeyMonitor)
    }

    // MARK: Canvas

    private var canvas: some View {
        ZStack {
            Color.canvasBackground
            ImageCanvas(image: session.displayImage)
            if session.isLoading {
                ProgressView().controlSize(.large)
            } else if let error = session.loadError {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "Photo could not be opened", bundle: .module),
                    message: error
                )
            }
        }
        .overlay(alignment: .top) {
            if session.isShowingOriginal {
                Text(String(localized: "Original", bundle: .module))
                    .font(.captionText.weight(.semibold))
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.xs)
                    .glassEffect(.regular, in: Capsule())
                    .padding(.top, DS.Spacing.m)
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.standard, value: session.isShowingOriginal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Press and hold on the canvas shows the original.
        .onLongPressGesture(minimumDuration: 0.15, perform: {}) { isPressing in
            session.isShowingOriginal = isPressing
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: onClose) {
                Label(String(localized: "Close Photo", bundle: .module), systemImage: "chevron.left")
            }
            .help(String(localized: "Close Photo", bundle: .module))
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                undoManager?.undo()
            } label: {
                Label(String(localized: "Undo", bundle: .module), systemImage: "arrow.uturn.backward")
            }
            .disabled(!(undoManager?.canUndo ?? false))
            .help(String(localized: "Undo", bundle: .module))

            Button {
                undoManager?.redo()
            } label: {
                Label(String(localized: "Redo", bundle: .module), systemImage: "arrow.uturn.forward")
            }
            .disabled(!(undoManager?.canRedo ?? false))
            .help(String(localized: "Redo", bundle: .module))

            Toggle(isOn: $session.isShowingOriginal) {
                Label(String(localized: "Show Original", bundle: .module), systemImage: "square.split.2x1")
            }
            .help(String(localized: "Show Original (hold \\)", bundle: .module))
        }
    }

    // MARK: Keyboard

    /// Holding `\` shows the original; releasing returns to the edit.
    /// A local event monitor is used because SwiftUI menus don't deliver key-up events.
    private func installCompareKeyMonitor() {
        guard compareKeyMonitor == nil else { return }
        compareKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [session] event in
            guard event.charactersIgnoringModifiers == "\\",
                event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty,
                !(NSApp.keyWindow?.firstResponder is NSText)
            else { return event }
            MainActor.assumeIsolated {
                session.isShowingOriginal = event.type == .keyDown
            }
            return nil
        }
    }

    private func removeCompareKeyMonitor() {
        if let compareKeyMonitor {
            NSEvent.removeMonitor(compareKeyMonitor)
        }
        compareKeyMonitor = nil
    }
}
