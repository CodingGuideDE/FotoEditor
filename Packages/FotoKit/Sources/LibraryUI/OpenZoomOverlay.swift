import DesignSystem
import SwiftUI

/// Grows the clicked thumbnail from its place in the grid to the editor canvas, then fades out
/// over the editor that has appeared behind it (DESIGN_GUIDELINES.md §3.4). Purely visual: it
/// never takes clicks. Callers skip it when Reduce Motion is on.
public struct OpenZoomOverlay: View {
    private let origin: PhotoOpenOrigin
    private let onFinished: () -> Void
    @State private var isExpanded = false
    @State private var isFaded = false

    /// Animation for switching between library and editor underneath the zoom.
    public static let screenSwitch = DS.Motion.standard

    public init(origin: PhotoOpenOrigin, onFinished: @escaping () -> Void) {
        self.origin = origin
        self.onFinished = onFinished
    }

    public var body: some View {
        GeometryReader { proxy in
            if let image = origin.image {
                let container = proxy.frame(in: .global)
                let start = origin.frame.offsetBy(dx: -container.minX, dy: -container.minY)
                let end = Self.canvasRect(for: image, in: proxy.size)
                let rect = isExpanded ? end : start
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    .clipShape(RoundedRectangle(cornerRadius: isExpanded ? 0 : DS.Radius.thumbnail))
                    .position(x: rect.midX, y: rect.midY)
                    .opacity(isFaded ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: run)
    }

    private func run() {
        guard origin.image != nil else {
            onFinished()
            return
        }
        withAnimation(DS.Motion.openZoom) {
            isExpanded = true
        } completion: {
            withAnimation(DS.Motion.openZoomFadeOut) {
                isFaded = true
            } completion: {
                onFinished()
            }
        }
    }

    /// Where the editor shows the whole photo: left of the inspector, fitted with a margin.
    // SPEC: Approximates the canvas' fit-to-window placement; the fade-out hides small offsets.
    static func canvasRect(for image: CGImage, in size: CGSize) -> CGRect {
        let area = CGRect(x: 0, y: 0, width: max(size.width - DS.Size.inspectorWidth, 1), height: size.height)
            .insetBy(dx: DS.Spacing.xl, dy: DS.Spacing.xl)
        let aspect = image.height > 0 ? CGFloat(image.width) / CGFloat(image.height) : 1
        var width = area.width
        var height = width / aspect
        if height > area.height {
            height = area.height
            width = height * aspect
        }
        return CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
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
