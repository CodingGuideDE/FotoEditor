import EditModel
import Foundation

/// What the HSL panel's sliders edit: one of the eight bands or a color range picked
/// from the photo.
public enum HSLSelection: Hashable, Sendable {
    case band(HSLBand)
    case colorRange(UUID)
}
