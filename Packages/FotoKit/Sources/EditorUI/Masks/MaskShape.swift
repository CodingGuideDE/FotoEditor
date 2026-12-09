import EditModel
import Foundation

/// The kinds of masks the user can add (PRODUCT_SPEC.md §7).
// SPEC: Luminance range and adding further components to a mask follow later in M6; the model
// already supports components.
public enum MaskShape: String, CaseIterable, Identifiable, Sendable {
    // Found by object detection (Vision).
    case subject
    case person
    case background
    /// Any object, picked and refined by clicks (macOS 27).
    case object
    // Drawn by hand.
    case linearGradient
    case radialGradient
    case brush
    case lasso

    /// Shapes found by object detection, shown first in the "Add Mask" menu.
    /// "Object" needs Vision's iterative segmentation, which exists from macOS 27 on.
    static var detected: [MaskShape] {
        if #available(macOS 27.0, *) {
            [.object, .subject, .person, .background]
        } else {
            [.subject, .person, .background]
        }
    }
    static let drawn: [MaskShape] = [.linearGradient, .radialGradient, .brush, .lasso]

    /// The detection target of a detected shape.
    var subjectTarget: SubjectMask.Target? {
        switch self {
        case .subject: .subject
        case .person: .person
        case .background: .background
        default: nil
        }
    }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .linearGradient: String(localized: "Linear Gradient", bundle: .module)
        case .radialGradient: String(localized: "Radial Gradient", bundle: .module)
        case .brush: String(localized: "Brush", bundle: .module)
        case .lasso: String(localized: "Lasso", bundle: .module)
        case .subject: String(localized: "Subject", bundle: .module)
        case .person: String(localized: "Person", bundle: .module)
        case .background: String(localized: "Background", bundle: .module)
        case .object: String(localized: "Object", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .linearGradient: "rectangle.tophalf.filled"
        case .radialGradient: "circle.circle"
        case .brush: "paintbrush.pointed"
        case .lasso: "lasso"
        case .subject: "viewfinder"
        case .person: "person.fill"
        case .background: "mountain.2"
        case .object: "hand.tap"
        }
    }

    /// A new component of this shape with default geometry.
    var defaultComponent: MaskComponent {
        switch self {
        case .linearGradient: MaskComponent(kind: .linearGradient(LinearGradientMask()))
        case .radialGradient: MaskComponent(kind: .radialGradient(RadialGradientMask()))
        case .brush: MaskComponent(kind: .brush(BrushMask()))
        case .lasso: MaskComponent(kind: .lasso(LassoMask()))
        case .subject: MaskComponent(kind: .subject(SubjectMask(target: .subject)))
        case .person: MaskComponent(kind: .subject(SubjectMask(target: .person)))
        case .background: MaskComponent(kind: .subject(SubjectMask(target: .background)))
        case .object: MaskComponent(kind: .object(ObjectMask()))
        }
    }

    /// The shape of a mask, from its first component.
    init?(_ mask: LocalAdjustmentMask) {
        switch mask.components.first?.kind {
        case .linearGradient: self = .linearGradient
        case .radialGradient: self = .radialGradient
        case .brush: self = .brush
        case .lasso: self = .lasso
        case .subject(let subject):
            switch subject.target {
            case .subject: self = .subject
            case .person: self = .person
            case .background: self = .background
            }
        case .object: self = .object
        case nil: return nil
        }
    }
}
