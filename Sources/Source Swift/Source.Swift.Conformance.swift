#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public struct Conformance: Sendable, Hashable {
            public let type: Swift.String
            public let protocols: [Swift.String]
            public let requirements: [Requirement]
            public let scope: Swift.String?

            public init(type: Swift.String, protocols: [Swift.String], requirements: [Requirement] = [], scope: Swift.String? = nil) {
                self.type = type
                self.protocols = protocols
                self.requirements = requirements
                self.scope = scope
            }
        }
    }
#endif
