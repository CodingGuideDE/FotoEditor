import AppKit
import DesignSystem
import MediaIO
import SwiftUI

/// Settings of the editor layout that the app's menus share with the editor.
public enum EditorLayout {
    /// User defaults key: the filmstrip below the canvas is shown (F, View menu).
    public static let showsFilmstripKey = "editor.showsFilmstrip"
}

/// The editor screen: canvas on the left, inspector on the right, the optional filmstrip below
/// the canvas (DESIGN_GUIDELINES.md §2.1). The filmstrip comes from the app, which knows the
/// library; the inspector keeps the full window height.
public struct EditorView<Filmstrip: View>: View {
    @Bindable private var session: EditorSession
    private let onClose: () -> Void
    private let filmstrip: Filmstrip

    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var compareKeyMonitor: Any?
    /// Counts pointer movements over the canvas; the zoom capsule hides 2 s after the last one.
    @State private var canvasActivity = 0
    /// Position of the before/after line, 0…1 of the canvas width.
    @State private var compareSplit = DS.Motion.compareDefaultSplit
    /// Capture data below the file name ("Canon EOS R5 · 35 mm · ƒ/2.8 …"); empty if unknown.
    @State private var photoInfo = ""
    @AppStorage(EditorLayout.showsFilmstripKey) private var showsFilmstrip = true

    public init(session: EditorSession, onClose: @escaping () -> Void, @ViewBuilder filmstrip: () -> Filmstrip) {
        self.session = session
        self.onClose = onClose
        self.filmstrip = filmstrip()
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                canvas
                if showsFilmstrip, Filmstrip.self != EmptyView.self {
                    Divider()
                    filmstrip
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : DS.Motion.standard, value: showsFilmstrip)
            Divider()
            InspectorView(session: session)
        }
        .preferredColorScheme(.dark)
        .navigationTitle(session.fileName)
        .navigationSubtitle(photoInfo)
        .task(id: session.url) { photoInfo = await Self.photoInfo(of: session.url) }
        .toolbar { toolbarContent }
        .focusedSceneValue(session)
        // Keyed by the session, not its URL: opening the same photo again (e.g. a double click
        // in the library) makes a new session that must load too.
        .task(id: ObjectIdentifier(session)) { await session.load() }
        .onAppear {
            session.undoManager = undoManager
            installCompareKeyMonitor()
        }
        .onChange(of: undoManager) { _, newValue in session.undoManager = newValue }
        .onDisappear(perform: removeCompareKeyMonitor)
        .sheet(isPresented: $session.isExportPresented) {
            ExportSheet(session: session)
        }
    }

    /// Reads the capture data off the main thread. The session holds the file's sandbox access.
    private static func photoInfo(of url: URL) async -> String {
        await Task.detached(priority: .utility) {
            (try? ImageMetadata.read(from: url)).map { PhotoInfo.summary(of: $0) } ?? ""
        }.value
    }

    // MARK: Canvas

    private var canvas: some View {
        ZStack {
            Color.canvasBackground
            ImageCanvas(
                image: session.displayImage,
                cropZoom: session.cropZoom,
                showsWholePhoto: session.isCropping,
                animatesCropZoom: !reduceMotion,
                viewport: session.canZoom ? session.viewport : .fit,
                interaction: canvasInteraction,
                onFirstImagePresented: { [session] in session.photoWasPresented() })
            if let before = session.compareImage {
                CompareBeforeLayer(
                    image: before, viewport: session.canZoom ? session.viewport : .fit, split: compareSplit)
            }
            if session.isCropping, !session.isShowingOriginal, let source = session.source {
                CropOverlay(session: session, displayedImageSize: source.image.extent.size)
                    .transition(cropOverlayTransition)
            }
            // Drag to pan and double-click to zoom, where the tool doesn't use the canvas itself.
            if session.canZoom, !session.isPickingFromCanvas,
                !(session.selectedTool == .masks && session.selectedMask != nil)
            {
                ZoomPanLayer(session: session)
            }
            if session.isPickingFromCanvas {
                pickOverlay
            } else if session.selectedTool == .masks, !session.isShowingOriginal, let source = session.source {
                MaskCanvasOverlay(session: session, imageSize: source.image.extent.size)
            }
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
        // Press and hold on the canvas shows the original. Attached to the canvas only, before
        // the overlays: clicking the zoom buttons or the mask badge must not show the original.
        // Not while cropping: there a press starts dragging the crop box.
        // Not while a pipette is active: there a click picks a color. A release may still
        // arrive after the pick ended pick mode; it only ever turns the original off.
        // Not while editing a mask: there a press paints or drags a handle.
        .onLongPressGesture(minimumDuration: 0.15, perform: {}) { isPressing in
            guard !session.isCropping else { return }
            guard !(isPressing && session.isPickingFromCanvas) else { return }
            guard !(isPressing && session.selectedTool == .masks && session.selectedMask != nil) else { return }
            session.isShowingOriginal = isPressing
        }
        // Above the canvas layers, so the line can be dragged in every tool.
        .overlay {
            if session.compareImage != nil {
                CompareSplitHandle(split: $compareSplit)
            }
        }
        .overlay(alignment: .top) {
            if session.isPickingWhiteBalance {
                canvasHint(
                    String(localized: "Click something neutral grey or white · Esc to cancel", bundle: .module))
            } else if session.isPickingHSLColor {
                canvasHint(String(localized: "Click a color in the photo · Esc to cancel", bundle: .module))
            } else if session.isShowingOriginal {
                canvasHint(String(localized: "Original", bundle: .module))
            }
        }
        .overlay(alignment: .bottom) {
            if session.canZoom {
                ZoomControls(session: session, activity: canvasActivity)
            }
        }
        // The tool panel edits a mask, not the whole photo.
        .overlay(alignment: .bottomTrailing) {
            if session.selectedTool.canEditMask, let mask = session.targetMask {
                MaskTargetBadge(session: session, mask: mask)
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.standard, value: session.targetMaskID)
        .animation(DS.Motion.standard, value: session.isShowingOriginal)
        .animation(DS.Motion.standard, value: session.compareImage != nil)
        .animation(DS.Motion.standard, value: session.isPickingFromCanvas)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onContinuousHover { _ in canvasActivity &+= 1 }
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            session.updateCanvasMetrics(size: size, displayScale: displayScale)
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            session.updateCanvasFrame(frame)
        }
        .onChange(of: displayScale) { _, scale in
            session.updateCanvasMetrics(size: session.canvasSize, displayScale: scale)
        }
    }

    /// Entering the crop tool: the canvas first zooms out to the whole photo, then the crop box
    /// fades in on top. Leaving it: the box disappears at once and the canvas, which draws the
    /// same dim as the overlay, zooms in.
    private var cropOverlayTransition: AnyTransition {
        let delay = reduceMotion || session.cropZoom == nil ? 0 : DS.Motion.cropZoomDuration
        return .asymmetric(
            insertion: .opacity.animation(DS.Motion.standard.delay(delay)),
            removal: .identity)
    }

    /// Pinch, ⌘-scroll, scroll and space-drag over the canvas (CanvasEventMonitor).
    private var canvasInteraction: CanvasInteraction {
        CanvasInteraction(
            isEnabled: { [session] in session.canZoom },
            isZoomed: { [session] in !session.viewport.isFit },
            zoom: { [session] factor, anchor in session.zoom(by: factor, anchor: anchor) },
            pan: { [session] translation in session.pan(by: translation) })
    }

    private func canvasHint(_ text: String) -> some View {
        Text(text)
            .font(.captionText.weight(.semibold))
            .padding(.horizontal, DS.Spacing.m)
            .padding(.vertical, DS.Spacing.xs)
            .glassEffect(.regular, in: Capsule())
            .padding(.top, DS.Spacing.m)
            // Only a label: presses and pipette clicks go through to the photo.
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    /// Catches the click of the HSL or white balance pipette. The canvas draws the photo aspect-fit and
    /// centred, so the click is mapped back the same way (ImageCanvas).
    private var pickOverlay: some View {
        GeometryReader { proxy in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { location in
                    guard let point = imagePoint(for: location, in: proxy.size) else { return }
                    Task {
                        if session.isPickingWhiteBalance {
                            await session.pickWhiteBalance(
                                at: point, actionName: String(localized: "Pick White Balance", bundle: .module))
                        } else {
                            await session.pickHSLColor(
                                at: point, actionName: String(localized: "Pick Color", bundle: .module))
                        }
                    }
                }
                .pointerStyle(.rectSelection)  // crosshair
        }
    }

    /// Converts a point in the canvas (top-left origin, points) to Core Image coordinates
    /// of the displayed image, or `nil` when it lies outside the photo.
    private func imagePoint(for location: CGPoint, in size: CGSize) -> CGPoint? {
        guard let extent = session.displayImage?.extent, extent.width > 0, extent.height > 0,
            size.width > 0, size.height > 0
        else { return nil }
        // Same placement as the canvas, including zoom and pan.
        let viewport = session.canZoom ? session.viewport : .fit
        let displayed = viewport.displayedRect(contentSize: extent.size, viewSize: size)
        let x = (location.x - displayed.minX) / displayed.width
        let y = (location.y - displayed.minY) / displayed.height
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }
        // Core Image's origin is bottom-left.
        return CGPoint(x: extent.minX + x * extent.width, y: extent.minY + (1 - y) * extent.height)
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: onClose) {
                Label(String(localized: "Library", bundle: .module), systemImage: "chevron.left")
                    .labelStyle(.titleAndIcon)
            }
            .help(String(localized: "Back to Library (Esc)", bundle: .module))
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

            // Split view with a draggable line; holding \ still shows the whole original.
            Toggle(isOn: $session.isComparing) {
                Label(String(localized: "Before/After", bundle: .module), systemImage: "square.split.2x1")
            }
            .disabled(!session.canCompare)
            .help(String(localized: "Before/After (Y) · hold \\ for the original", bundle: .module))

            if Filmstrip.self != EmptyView.self {
                Toggle(isOn: $showsFilmstrip) {
                    Label(String(localized: "Filmstrip", bundle: .module), systemImage: "film")
                }
                .help(String(localized: "Show or Hide Filmstrip (F)", bundle: .module))
            }
        }
        ToolbarItem(placement: .primaryAction) {
            VersionsButton(session: session)
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        // The one primary action of the screen (DESIGN_GUIDELINES.md §2.1).
        ToolbarItem(placement: .primaryAction) {
            Button {
                session.isExportPresented = true
            } label: {
                Label(String(localized: "Export", bundle: .module), systemImage: "square.and.arrow.up")
                    .labelStyle(.titleOnly)
            }
            .buttonStyle(.glassProminent)
            .disabled(session.source == nil)
            .help(String(localized: "Export (⇧⌘E)", bundle: .module))
        }
    }

    // MARK: Keyboard

    private static var escapeKeyCode: UInt16 { 53 }

    /// Holding `\` shows the original; releasing returns to the edit.
    /// A local event monitor is used because SwiftUI menus don't deliver key-up events.
    private func installCompareKeyMonitor() {
        guard compareKeyMonitor == nil else { return }
        compareKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [session] event in
            // Esc ends the active pipette (HSL or white balance).
            if event.type == .keyDown, event.keyCode == Self.escapeKeyCode,
                MainActor.assumeIsolated({ session.isPickingFromCanvas })
            {
                MainActor.assumeIsolated { session.cancelCanvasPick() }
                return nil
            }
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

extension EditorView where Filmstrip == EmptyView {
    /// An editor without filmstrip.
    public init(session: EditorSession, onClose: @escaping () -> Void) {
        self.init(session: session, onClose: onClose) { EmptyView() }
    }
}
