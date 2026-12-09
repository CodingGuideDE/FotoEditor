import Foundation

/// A draggable handle of the crop box.
public enum CropHandle: CaseIterable, Sendable, Hashable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    /// −1 = moves the left edge, +1 = the right edge, 0 = neither.
    public var horizontal: Int {
        switch self {
        case .topLeft, .left, .bottomLeft: -1
        case .topRight, .right, .bottomRight: 1
        case .top, .bottom: 0
        }
    }

    /// −1 = moves the top edge, +1 = the bottom edge, 0 = neither.
    public var vertical: Int {
        switch self {
        case .topLeft, .top, .topRight: -1
        case .bottomLeft, .bottom, .bottomRight: 1
        case .left, .right: 0
        }
    }

    public var isCorner: Bool { horizontal != 0 && vertical != 0 }

    /// Position of the handle on `rect`, normalized.
    public func position(on rect: NormalizedRect) -> (x: Double, y: Double) {
        let x = horizontal < 0 ? rect.x : horizontal > 0 ? rect.maxX : rect.midX
        let y = vertical < 0 ? rect.y : vertical > 0 ? rect.maxY : rect.midY
        return (x, y)
    }
}
