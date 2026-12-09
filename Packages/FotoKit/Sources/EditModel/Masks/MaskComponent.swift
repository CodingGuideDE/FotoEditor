import Foundation

/// One building block of a mask. Components are combined in order (ARCHITECTURE.md §3.2).
public struct MaskComponent: Codable, Sendable, Hashable {
    public enum Operation: String, Codable, Sendable, CaseIterable {
        /// Union with what came before (maximum).
        case add
        /// Removes this component's area from what came before.
        case subtract
        /// Keeps only the overlap (minimum).
        case intersect
    }

    public enum Kind: Sendable, Hashable {
        case linearGradient(LinearGradientMask)
        case radialGradient(RadialGradientMask)
        case brush(BrushMask)
        case lasso(LassoMask)
        /// Detected by Vision (added in schema 11).
        case subject(SubjectMask)
        /// Any object picked and refined by clicks (added in schema 12, macOS 27).
        case object(ObjectMask)
    }

    public var operation: Operation
    public var kind: Kind

    public init(operation: Operation = .add, kind: Kind) {
        self.operation = operation
        self.kind = kind
    }
}

// MARK: - Codable

/// Persisted as `{ "type": "radialGradient", "radialGradient": { … } }`, so new kinds can be
/// added without touching existing JSON.
extension MaskComponent.Kind: Codable {
    private enum KindType: String, Codable {
        case linearGradient, radialGradient, brush, lasso, subject, object
    }

    private enum CodingKeys: String, CodingKey {
        case type, linearGradient, radialGradient, brush, lasso, subject, object
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(KindType.self, forKey: .type) {
        case .linearGradient:
            self = .linearGradient(try container.decode(LinearGradientMask.self, forKey: .linearGradient))
        case .radialGradient:
            self = .radialGradient(try container.decode(RadialGradientMask.self, forKey: .radialGradient))
        case .brush:
            self = .brush(try container.decode(BrushMask.self, forKey: .brush))
        case .lasso:
            self = .lasso(try container.decode(LassoMask.self, forKey: .lasso))
        case .subject:
            self = .subject(try container.decode(SubjectMask.self, forKey: .subject))
        case .object:
            self = .object(try container.decode(ObjectMask.self, forKey: .object))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .linearGradient(let gradient):
            try container.encode(KindType.linearGradient, forKey: .type)
            try container.encode(gradient, forKey: .linearGradient)
        case .radialGradient(let gradient):
            try container.encode(KindType.radialGradient, forKey: .type)
            try container.encode(gradient, forKey: .radialGradient)
        case .brush(let brush):
            try container.encode(KindType.brush, forKey: .type)
            try container.encode(brush, forKey: .brush)
        case .lasso(let lasso):
            try container.encode(KindType.lasso, forKey: .type)
            try container.encode(lasso, forKey: .lasso)
        case .subject(let subject):
            try container.encode(KindType.subject, forKey: .type)
            try container.encode(subject, forKey: .subject)
        case .object(let object):
            try container.encode(KindType.object, forKey: .type)
            try container.encode(object, forKey: .object)
        }
    }
}
