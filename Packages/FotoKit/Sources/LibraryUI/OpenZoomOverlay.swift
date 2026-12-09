import DesignSystem
import SwiftUI

/// Grows the clicked thumbnail from its place in the grid to where the editor canvas shows the
/// photo, waits there until the canvas has drawn the photo, then fades out over it
/// (DESIGN_GUIDELINES.md §3.4). Purely visual: it never takes clicks. Callers skip it when Reduce
/// Motion is on.
public struct OpenZoomOverlay: View {
    private let origin: PhotoOpenOrigin
    private let canvasFrame: CGRect
    private let isReady: Bool
    private let onFinished: () -> Void
    @State private var isExpanded = false
    @State private var didExpand = false
    @State private var isFaded = false

    /// Animation for switching between library and editor underneath the zoom.
    public static let screenSwitch = DS.Motion.standard

    /// - Parameters:
    ///   - canvasFrame: The editor canvas in global coordinates (`.zero` until it is laid out).
    ///   - isReady: The canvas shows the photo (or failed to load it); the thumbnail may go.
    public init(origin: PhotoOpenOrigin, canvasFrame: CGRect, isReady: Bool, onFinished: @escaping () -> Void) {
        self.origin = origin
        self.canvasFrame = canvasFrame
        self.isReady = isReady
        self.onFinished = onFinished
    }

    public var body: some View {
        GeometryReader { proxy in
            if let image = origin.image {
                let container = proxy.frame(in: .global)
                let start = origin.frame.offsetBy(dx: -container.minX, dy: -container.minY)
                let canvas =
                    canvasFrame.isEmpty
                    ? Self.estimatedCanvas(in: proxy.size)
                    : canvasFrame.offsetBy(dx: -container.minX, dy: -container.minY)
                let rect = isExpanded ? Self.fit(image, in: canvas) : start
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: isExpanded ? 0 : DS.Radius.thumbnail))
                    .position(x: rect.midX, y: rect.midY)
                    .opacity(isFaded ? 0 : 1)
                    // The canvas may report its frame after the zoom started; follow it smoothly.
                    .animation(didExpand ? DS.Motion.standard : nil, value: canvasFrame)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: run)
        .onChange(of: isReady) { fadeOutIfReady() }
        .task {
            // Never cover the editor for long, even if the photo takes ages or never draws.
            try? await Task.sleep(for: DS.Motion.openZoomMaximumHold)
            fadeOut()
        }
    }

    private func run() {
        guard origin.image != nil else {
            onFinished()
            return
        }
        withAnimation(DS.Motion.openZoom) {
            isExpanded = true
        } completion: {
            didExpand = true
            fadeOutIfReady()
        }
    }

    private func fadeOutIfReady() {
        guard didExpand, isReady else { return }
        fadeOut()
    }

    private func fadeOut() {
        guard !isFaded else { return }
        withAnimation(DS.Motion.openZoomFadeOut) {
            isFaded = true
        } completion: {
            onFinished()
        }
    }

    /// The canvas' fit-to-view placement (CanvasViewport.fit): the photo as large as possible,
    /// centered, without margin.
    static func fit(_ image: CGImage, in area: CGRect) -> CGRect {
        guard image.width > 0, image.height > 0, area.width > 0, area.height > 0 else { return area }
        let scale = min(area.width / CGFloat(image.width), area.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        return CGRect(
            x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
    }

    /// Until the editor reports its canvas: the window left of the inspector.
    static func estimatedCanvas(in size: CGSize) -> CGRect {
        CGRect(x: 0, y: 0, width: max(size.width - DS.Size.inspectorWidth, 1), height: size.height)
    }
}

/// A closing photo: the picture of its edit and where the canvas showed it (global coordinates).
public struct PhotoCloseZoom: Identifiable {
    /// Long edge of the closing picture: sharp on a large canvas, quick to render.
    public static let snapshotPixelSize: CGFloat = 1600
    /// Closing waits at most this long for the picture; otherwise it only crossfades.
    public static let snapshotTimeout = DS.Motion.closeZoomSnapshotTimeout

    public let id = UUID()
    public let assetID: UUID
    public let image: CGImage
    public let frame: CGRect

    public init(assetID: UUID, image: CGImage, frame: CGRect) {
        self.assetID = assetID
        self.image = image
        self.frame = frame
    }
}

/// The reverse of `OpenZoomOverlay`: the edited photo shrinks from the canvas into its thumbnail,
/// which the library hides meanwhile. Without a visible thumbnail (filtered out, not laid out)
/// it shrinks a little and fades. Purely visual.
public struct CloseZoomOverlay: View {
    private let zoom: PhotoCloseZoom
    private let target: CGRect?
    private let onFinished: () -> Void
    @State private var isShrunk = false

    /// - Parameter target: The thumbnail's frame in global coordinates, once the library knows it.
    public init(zoom: PhotoCloseZoom, target: CGRect?, onFinished: @escaping () -> Void) {
        self.zoom = zoom
        self.target = target
        self.onFinished = onFinished
    }

    public var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let start = zoom.frame.offsetBy(dx: -container.minX, dy: -container.minY)
            let end = target?.offsetBy(dx: -container.minX, dy: -container.minY)
            let rect = isShrunk ? (end ?? Self.shrunk(start)) : start
            Image(decorative: zoom.image, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: rect.width, height: rect.height)
                .clipShape(RoundedRectangle(cornerRadius: isShrunk ? DS.Radius.thumbnail : 0))
                .position(x: rect.midX, y: rect.midY)
                .opacity(isShrunk && end == nil ? 0 : 1)
                // The thumbnail may report its final place (after scrolling) a moment later.
                .animation(isShrunk ? DS.Motion.standard : nil, value: target)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            // One frame for the library to appear, scroll to the photo and report its thumbnail.
            try? await Task.sleep(for: .milliseconds(32))
            withAnimation(DS.Motion.closeZoom) {
                isShrunk = true
            } completion: {
                onFinished()
            }
        }
    }

    private static func shrunk(_ rect: CGRect) -> CGRect {
        rect.insetBy(dx: rect.width * 0.1, dy: rect.height * 0.1)
    }
}

/// Size of the library grid's cells, for the toolbar slider and ⌘+ / ⌘−.
public enum LibraryThumbnailSize {
    public static let standard = DS.Size.libraryThumbnail
    public static let range = DS.Size.libraryThumbnailRange

    public static func clamped(_ size: CGFloat) -> CGFloat {
        min(max(size, range.lowerBound), range.upperBound)
    }

    public static func larger(than size: CGFloat) -> CGFloat {
        clamped(size + DS.Size.libraryThumbnailStep)
    }

    public static func smaller(than size: CGFloat) -> CGFloat {
        clamped(size - DS.Size.libraryThumbnailStep)
    }
}
