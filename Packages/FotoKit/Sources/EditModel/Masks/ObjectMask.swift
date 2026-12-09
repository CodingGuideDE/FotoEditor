import Foundation

/// Any object picked by clicking it, then refined with more clicks (Vision's iterative
/// segmentation, macOS 27). Unlike `SubjectMask`, it is not limited to what Vision considers a
/// subject: a cup, a tree, a car, a single cloud.
///
/// The recipe stores only the clicks; the mask is computed from the photo and cached. The first
/// included click starts the object; later clicks add a region (`isExcluded == false`) or take
/// one away (`isExcluded == true`), in order.
public struct ObjectMask: Codable, Sendable, Hashable {
    public struct Prompt: Codable, Sendable, Hashable {
        /// Normalized, top-left origin, on the oriented original photo (like all mask coordinates).
        public var point: NormalizedPoint
        public var isExcluded: Bool

        public init(point: NormalizedPoint, isExcluded: Bool = false) {
            self.point = point
            self.isExcluded = isExcluded
        }
    }

    public static let featherRange: ClosedRange<Double> = 0...100
    /// Vision's own edge. Also what object masks from before schema 14 use, so they look unchanged.
    // SPEC: PRODUCT_SPEC doesn't give a default; 0 keeps Vision's edge (lasso uses 20).
    public static let defaultFeather = 0.0

    public var prompts: [Prompt]
    /// Softness of the edge, 0 (Vision's edge) … 100 (very soft). Added in schema 14.
    public var feather: Double

    public init(prompts: [Prompt] = [], feather: Double = ObjectMask.defaultFeather) {
        self.prompts = prompts
        self.feather = feather
    }

    /// Most clicks (included and excluded together) Vision's iterative segmentation accepts per
    /// object; more fail with "Exceeded number of points" (measured on macOS 27.2).
    public static let maximumPrompts = 13

    /// Whether another click can refine the object.
    public var canAddPrompt: Bool { prompts.count < Self.maximumPrompts }

    /// What Vision computes: the object without its edge softness, and only the first
    /// `maximumPrompts` clicks. Computed masks are cached by it, so changing the feather never
    /// runs Vision again.
    // SPEC: Recipes saved before the limit was enforced can hold more clicks. Using the first 13
    // reproduces what the editor showed then (it kept the last mask Vision could compute) and
    // keeps the recipe unchanged, so no migration is needed.
    public var detection: ObjectMask {
        ObjectMask(prompts: Array(prompts.prefix(Self.maximumPrompts)))
    }

    /// The click that starts the object: the first included one. `nil` until the user clicked
    /// into the photo; the mask is empty until then.
    public var seed: Prompt? { prompts.first { !$0.isExcluded } }

    /// The clicks after the seed that refine the object, in order.
    public var refinements: [Prompt] {
        guard let seedIndex = prompts.firstIndex(where: { !$0.isExcluded }) else { return [] }
        return prompts.enumerated().filter { $0.offset != seedIndex }.map(\.element)
    }
}

extension EditRecipe {
    /// The object masks of the recipe that have a seed, i.e. need Vision to render, as
    /// `ObjectMask.detection` (without feather) and each only once.
    public var objectMasks: [ObjectMask] {
        var result: [ObjectMask] = []
        for component in masks.flatMap(\.components) {
            if case .object(let object) = component.kind, object.seed != nil, !result.contains(object.detection) {
                result.append(object.detection)
            }
        }
        return result
    }
}
