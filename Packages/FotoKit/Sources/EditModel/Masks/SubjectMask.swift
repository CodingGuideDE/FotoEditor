import Foundation

/// A mask found by object detection (Vision) instead of drawn by hand: the photo's subjects,
/// its people, or the background behind them.
///
/// The recipe stores only *what* was selected, never the detected pixels: the mask is computed
/// from the photo when it is rendered (and cached). `points` are clicks on the photo; each
/// selects the detected object under it. Storing clicks instead of object numbers keeps the
/// selection stable if a later detection numbers the objects differently.
public struct SubjectMask: Codable, Sendable, Hashable {
    public enum Target: String, Codable, Sendable, CaseIterable {
        /// Any foreground object (people, animals, things), class-agnostic.
        case subject
        /// People only, each person separately.
        case person
        /// Everything except the subjects: the inverted subject mask.
        case background

        /// The kind of detection this target needs. The background is derived from subjects.
        public var detection: Detection {
            switch self {
            case .subject, .background: .subjects
            case .person: .people
            }
        }
    }

    /// The two detections Vision runs; each finds separate objects ("instances").
    public enum Detection: String, Sendable, CaseIterable {
        case subjects
        case people
    }

    public var target: Target
    /// Clicks that pick single objects. Empty = all detected objects of `target`.
    /// For `background`, the picked subjects are the ones left out of the background.
    public var points: [NormalizedPoint]

    public init(target: Target, points: [NormalizedPoint] = []) {
        self.target = target
        self.points = points
    }

    /// `true` when every detected object is used, `false` when only clicked ones are.
    public var selectsAllObjects: Bool { points.isEmpty }
}

extension EditRecipe {
    /// The detections the recipe's masks need. Rendering paths (editor, export, thumbnails)
    /// run these before rendering; empty for recipes without subject masks.
    public var requiredDetections: Set<SubjectMask.Detection> {
        var result: Set<SubjectMask.Detection> = []
        for mask in masks {
            for component in mask.components {
                if case .subject(let subject) = component.kind {
                    result.insert(subject.target.detection)
                }
            }
        }
        return result
    }
}
