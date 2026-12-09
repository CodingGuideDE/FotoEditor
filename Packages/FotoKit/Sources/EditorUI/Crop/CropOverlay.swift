import DesignSystem
import EditModel
import SwiftUI

/// The crop box drawn over the uncropped photo: dimmed surroundings, rule-of-thirds grid,
/// and eight handles. Dragging a handle resizes the box within the selected format;
/// dragging inside moves it. All math is delegated to `CropGeometry`.
///
/// Placement must match `ImageCanvas`, which draws the image aspect-fit and centered.
struct CropOverlay: View {
    @Bindable var session: EditorSession
    /// Size of the displayed (uncropped) image, used for the aspect-fit layout.
    let displayedImageSize: CGSize

    /// Crop when the current drag began; `nil` while not dragging.
    @State private var cropAtDragStart: NormalizedRect?

    var body: some View {
        GeometryReader { proxy in
            let imageFrame = Self.aspectFitFrame(for: displayedImageSize, in: proxy.size)
            let box = Self.boxFrame(session.crop, in: imageFrame)
            ZStack(alignment: .topLeading) {
                dimming(viewSize: proxy.size, box: box)
                guides(in: box)
                Rectangle()
                    .path(in: box)
                    .stroke(Color.cropBorder, lineWidth: DS.Size.cropBorderWidth)
                    .allowsHitTesting(false)
                moveArea(box: box, imageFrame: imageFrame)
                ForEach(CropHandle.allCases, id: \.self) { handle in
                    handleView(handle, box: box, imageFrame: imageFrame)
                }
            }
        }
    }

    // MARK: Layout

    static func aspectFitFrame(for imageSize: CGSize, in viewSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (viewSize.width - size.width) / 2, y: (viewSize.height - size.height) / 2,
            width: size.width, height: size.height)
    }

    static func boxFrame(_ crop: NormalizedRect, in imageFrame: CGRect) -> CGRect {
        CGRect(
            x: imageFrame.minX + crop.x * imageFrame.width, y: imageFrame.minY + crop.y * imageFrame.height,
            width: crop.width * imageFrame.width, height: crop.height * imageFrame.height)
    }

    // MARK: Drawing

    private func dimming(viewSize: CGSize, box: CGRect) -> some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: viewSize))
            path.addRect(box)
        }
        .fill(Color.cropDim, style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }

    /// Lines per direction of the fine grid shown while straightening, to line up horizons.
    private static let straightenGridDivisions = 9

    private func guides(in box: CGRect) -> some View {
        Path { path in
            let fractions =
                session.isStraightening
                ? (1..<Self.straightenGridDivisions).map { Double($0) / Double(Self.straightenGridDivisions) }
                : [1.0 / 3, 2.0 / 3]
            for third in fractions {
                let x = box.minX + box.width * third
                let y = box.minY + box.height * third
                path.move(to: CGPoint(x: x, y: box.minY))
                path.addLine(to: CGPoint(x: x, y: box.maxY))
                path.move(to: CGPoint(x: box.minX, y: y))
                path.addLine(to: CGPoint(x: box.maxX, y: y))
            }
        }
        .stroke(cropAtDragStart == nil ? Color.cropGuide : Color.cropGuideActive, lineWidth: DS.Size.cropGuideWidth)
        .allowsHitTesting(false)
    }

    // MARK: Interaction

    private func moveArea(box: CGRect, imageFrame: CGRect) -> some View {
        Rectangle()
            .fill(Color.clear)
            .contentShape(Rectangle())
            .frame(width: max(box.width, 0), height: max(box.height, 0))
            .position(x: box.midX, y: box.midY)
            .pointerStyle(cropAtDragStart == nil ? .grabIdle : .grabActive)
            .gesture(
                drag(imageFrame: imageFrame) { start, dx, dy in
                    CropGeometry.moved(start, dx: dx, dy: dy)
                }
            )
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Crop frame", bundle: .module))
    }

    private func handleView(_ handle: CropHandle, box: CGRect, imageFrame: CGRect) -> some View {
        let hit = DS.Size.cropHitArea
        let position = Self.point(for: handle, on: box)
        // Edge handles are grabbable along the whole edge between the corners.
        let hitSize = CGSize(
            width: handle.horizontal == 0 ? max(box.width - hit, hit) : hit,
            height: handle.vertical == 0 ? max(box.height - hit, hit) : hit)
        return HandleMark(handle: handle)
            .frame(width: hitSize.width, height: hitSize.height)
            .contentShape(Rectangle())
            .position(position)
            .pointerStyle(.frameResize(position: Self.resizePosition(for: handle)))
            .gesture(
                drag(imageFrame: imageFrame) { [session] start, dx, dy in
                    let anchor = handle.position(on: start)
                    return CropGeometry.resized(
                        start, handle: handle, to: (anchor.x + dx, anchor.y + dy),
                        aspect: session.cropAspectRatio, imageSize: session.cropImageSize)
                }
            )
            .accessibilityElement()
            .accessibilityLabel(Self.accessibilityLabel(for: handle))
    }

    /// Shared drag handling: records undo for the whole drag, converts the translation to
    /// normalized image units and lets `update` compute the new crop from the start crop.
    private func drag(
        imageFrame: CGRect, update: @escaping (NormalizedRect, Double, Double) -> NormalizedRect
    ) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                guard imageFrame.width > 0, imageFrame.height > 0 else { return }
                let start: NormalizedRect
                if let cropAtDragStart {
                    start = cropAtDragStart
                } else {
                    start = session.crop
                    cropAtDragStart = start
                    session.beginInteraction()
                }
                let dx = value.translation.width / imageFrame.width
                let dy = value.translation.height / imageFrame.height
                session.setCrop(update(start, dx, dy), from: start)
            }
            .onEnded { _ in
                cropAtDragStart = nil
                session.endInteraction(actionName: String(localized: "Crop", bundle: .module))
            }
    }

    private static func point(for handle: CropHandle, on box: CGRect) -> CGPoint {
        let x = handle.horizontal < 0 ? box.minX : handle.horizontal > 0 ? box.maxX : box.midX
        let y = handle.vertical < 0 ? box.minY : handle.vertical > 0 ? box.maxY : box.midY
        return CGPoint(x: x, y: y)
    }

    private static func resizePosition(for handle: CropHandle) -> FrameResizePosition {
        switch handle {
        case .topLeft: .topLeading
        case .top: .top
        case .topRight: .topTrailing
        case .right: .trailing
        case .bottomRight: .bottomTrailing
        case .bottom: .bottom
        case .bottomLeft: .bottomLeading
        case .left: .leading
        }
    }

    private static func accessibilityLabel(for handle: CropHandle) -> String {
        switch handle {
        case .topLeft: String(localized: "Top left crop handle", bundle: .module)
        case .top: String(localized: "Top crop handle", bundle: .module)
        case .topRight: String(localized: "Top right crop handle", bundle: .module)
        case .right: String(localized: "Right crop handle", bundle: .module)
        case .bottomRight: String(localized: "Bottom right crop handle", bundle: .module)
        case .bottom: String(localized: "Bottom crop handle", bundle: .module)
        case .bottomLeft: String(localized: "Bottom left crop handle", bundle: .module)
        case .left: String(localized: "Left crop handle", bundle: .module)
        }
    }
}

/// Visible part of a handle: an L-shaped corner or a short bar centered on an edge,
/// drawn on the inside of the box border.
private struct HandleMark: View {
    let handle: CropHandle

    var body: some View {
        Canvas { context, size in
            let length = DS.Size.cropHandleLength
            let thickness = DS.Size.cropHandleThickness
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let sx = CGFloat(handle.horizontal)
            let sy = CGFloat(handle.vertical)
            var path = Path()
            if handle.isCorner {
                // Arms point from the corner into the box (opposite to sx/sy).
                let originX = sx > 0 ? center.x - length : center.x
                let originY = sy > 0 ? center.y - thickness : center.y
                path.addRect(CGRect(x: originX, y: originY, width: length, height: thickness))
                let armX = sx > 0 ? center.x - thickness : center.x
                let armY = sy > 0 ? center.y - length : center.y
                path.addRect(CGRect(x: armX, y: armY, width: thickness, height: length))
            } else if handle.horizontal != 0 {
                let x = sx > 0 ? center.x - thickness : center.x
                path.addRect(CGRect(x: x, y: center.y - length / 2, width: thickness, height: length))
            } else {
                let y = sy > 0 ? center.y - thickness : center.y
                path.addRect(CGRect(x: center.x - length / 2, y: y, width: length, height: thickness))
            }
            context.fill(path, with: .color(.cropHandle))
        }
    }
}
