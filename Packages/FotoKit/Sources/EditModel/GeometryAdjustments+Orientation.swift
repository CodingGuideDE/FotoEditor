import Foundation

/// Turning and mirroring as the user sees it (PRODUCT_SPEC.md §6): the whole current view
/// turns or mirrors, including crop, straighten and perspective, so the result looks exactly
/// like the previous view turned or mirrored.
extension GeometryAdjustments {
    /// The view turned 90° clockwise (`clockwise == false`: counterclockwise).
    public func rotated(clockwise: Bool) -> GeometryAdjustments {
        var result = self
        // Turns come before the flips: behind one mirror a turn on screen runs the other way.
        let isMirrored = flipHorizontal != flipVertical
        result.quarterTurns = ((quarterTurns + (clockwise != isMirrored ? 1 : 3)) % 4 + 4) % 4
        // Normalized points (x, y): clockwise → (1 − y, x), counterclockwise → (y, 1 − x).
        result.crop =
            clockwise
            ? NormalizedRect(x: 1 - crop.y - crop.height, y: crop.x, width: crop.height, height: crop.width)
            : NormalizedRect(x: crop.y, y: 1 - crop.x - crop.width, width: crop.height, height: crop.width)
        result.cropAspect.orientation = cropAspect.orientation == .landscape ? .portrait : .landscape
        // The edges move round with the photo: clockwise the top edge becomes the right one.
        if clockwise {
            result.perspectiveVertical = -perspectiveHorizontal
            result.perspectiveHorizontal = perspectiveVertical
        } else {
            result.perspectiveVertical = perspectiveHorizontal
            result.perspectiveHorizontal = -perspectiveVertical
        }
        return result.cleaned
    }

    /// The view mirrored left ↔ right.
    public func flippedHorizontally() -> GeometryAdjustments {
        var result = self
        result.flipHorizontal.toggle()
        result.crop.x = 1 - crop.x - crop.width
        result.straighten = -straighten
        result.perspectiveHorizontal = -perspectiveHorizontal
        return result.cleaned
    }

    /// The view mirrored top ↔ bottom.
    public func flippedVertically() -> GeometryAdjustments {
        var result = self
        result.flipVertical.toggle()
        result.crop.y = 1 - crop.y - crop.height
        result.straighten = -straighten
        result.perspectiveVertical = -perspectiveVertical
        return result.cleaned
    }

    /// Both flips are a half turn: stored as one, so the state stays simple. Avoids −0.
    private var cleaned: GeometryAdjustments {
        var result = self
        if result.flipHorizontal && result.flipVertical {
            result.flipHorizontal = false
            result.flipVertical = false
            result.quarterTurns = (result.quarterTurns + 2) % 4
        }
        result.straighten += 0
        result.perspectiveVertical += 0
        result.perspectiveHorizontal += 0
        return result
    }
}
