#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public enum Name: Sendable, Hashable, CaseIterable {
            case sendable
            case equatable
            case hashable
        }
    }

    extension Source.Swift.Conformance.Name {
        public var spelled: Swift.String {
            switch self {
            case .sendable: "Sendable"
            case .equatable: "Equatable"
            case .hashable: "Hashable"
            }
        }

        var declaring: Swift.Set<Swift.String> {
            switch self {
            case .sendable: ["Sendable"]
            case .equatable: ["Equatable", "Hashable", "Comparable", "Strideable"]
            case .hashable: ["Hashable"]
            }
        }
    }
#endif
