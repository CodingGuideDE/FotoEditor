import AppKit

/// What the canvas can ask the editor to do. Points are canvas view points, top-left origin.
@MainActor
struct CanvasInteraction {
    var isEnabled: () -> Bool
    var isZoomed: () -> Bool
    var zoom: (_ factor: CGFloat, _ anchor: CGPoint) -> Void
    var pan: (_ translation: CGSize) -> Void
}

/// Trackpad pinch, ⌘-scroll (zoom), scrolling (pan while zoomed) and space + drag (pan) over
/// the canvas.
///
/// A local event monitor instead of SwiftUI gestures: it sees the events before the SwiftUI
/// layers on top of the canvas (mask brush, lasso, handles), so space + drag pans in every tool
/// and nothing paints by accident. While a mouse button is held, scroll and pinch are ignored, so
/// they never move the photo under a running brush stroke or lasso.
@MainActor
final class CanvasEventMonitor {
    weak var view: NSView?
    var interaction: CanvasInteraction?

    private var monitor: Any?
    private var isSpaceDown = false
    private var lastDragPoint: CGPoint?

    private static let spaceKeyCode: UInt16 = 49
    /// Zoom per scroll unit: trackpads send many small precise deltas, mouse wheels few lines.
    private static let preciseScrollZoom = 0.01
    private static let lineScrollZoom = 0.1
    /// Points per line for mouse wheels without precise deltas.
    private static let lineScrollDistance: CGFloat = 10

    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.scrollWheel, .magnify, .keyDown, .keyUp, .leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            // Local monitors run on the main thread; the event never leaves it.
            nonisolated(unsafe) let event = event
            let consumed = MainActor.assumeIsolated { self?.consumes(event) ?? false }
            return consumed ? nil : event
        }
    }

    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        endSpacePan()
    }

    // MARK: Handling

    /// Handles `event` and returns `true` when it must not reach the views.
    private func consumes(_ event: NSEvent) -> Bool {
        guard let view, let window = view.window, event.window === window, let interaction,
            interaction.isEnabled()
        else {
            endSpacePan()
            return false
        }
        switch event.type {
        case .keyDown, .keyUp:
            return handleSpace(event, in: view)
        case .leftMouseDown:
            guard isSpaceDown, let point = point(of: event, in: view) else { return false }
            lastDragPoint = point
            NSCursor.closedHand.set()
            return true
        case .leftMouseDragged:
            guard let last = lastDragPoint else { return false }
            let point = flipped(view.convert(event.locationInWindow, from: nil), in: view)
            interaction.pan(CGSize(width: point.x - last.x, height: point.y - last.y))
            lastDragPoint = point
            return true
        case .leftMouseUp:
            guard lastDragPoint != nil else { return false }
            lastDragPoint = nil
            if isSpaceDown { NSCursor.openHand.set() }
            return true
        case .magnify:
            guard NSEvent.pressedMouseButtons == 0, let point = point(of: event, in: view) else { return false }
            interaction.zoom(1 + event.magnification, point)
            return true
        case .scrollWheel:
            return handleScroll(event, in: view, interaction: interaction)
        default:
            return false
        }
    }

    private func handleSpace(_ event: NSEvent, in view: NSView) -> Bool {
        guard event.keyCode == Self.spaceKeyCode,
            event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock).isEmpty
        else { return false }
        if event.type == .keyUp {
            guard isSpaceDown else { return false }
            endSpacePan()
            return true
        }
        if isSpaceDown { return true }  // key repeat
        // Space types a space in text fields and presses focused buttons; only take it over the canvas.
        guard !(view.window?.firstResponder is NSText), isMouseInside(view) else { return false }
        isSpaceDown = true
        NSCursor.openHand.set()
        return true
    }

    private func handleScroll(_ event: NSEvent, in view: NSView, interaction: CanvasInteraction) -> Bool {
        guard NSEvent.pressedMouseButtons == 0, let point = point(of: event, in: view) else { return false }
        if event.modifierFlags.contains(.command) {
            let perUnit = event.hasPreciseScrollingDeltas ? Self.preciseScrollZoom : Self.lineScrollZoom
            interaction.zoom(exp(event.scrollingDeltaY * perUnit), point)
            return true
        }
        guard interaction.isZoomed() else { return false }
        let distance = event.hasPreciseScrollingDeltas ? 1 : Self.lineScrollDistance
        interaction.pan(CGSize(width: event.scrollingDeltaX * distance, height: event.scrollingDeltaY * distance))
        return true
    }

    private func endSpacePan() {
        guard isSpaceDown || lastDragPoint != nil else { return }
        isSpaceDown = false
        lastDragPoint = nil
        NSCursor.arrow.set()
    }

    // MARK: Geometry

    /// The event's location in the canvas (top-left origin), or `nil` outside of it.
    private func point(of event: NSEvent, in view: NSView) -> CGPoint? {
        let local = view.convert(event.locationInWindow, from: nil)
        guard view.bounds.contains(local) else { return nil }
        return flipped(local, in: view)
    }

    private func isMouseInside(_ view: NSView) -> Bool {
        guard let window = view.window else { return false }
        let local = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        return view.bounds.contains(local)
    }

    private func flipped(_ point: CGPoint, in view: NSView) -> CGPoint {
        view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y)
    }
}
