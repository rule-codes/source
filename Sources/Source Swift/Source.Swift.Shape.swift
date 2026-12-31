#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift {
        @Memberwise
        public struct Shape: Sendable, Hashable {
            public let parameters: [Swift.String]
            public let requirements: [Requirement]
            @Default(false)
            public let isClass: Swift.Bool
            @Default(false)
            public let isHeldNowhere: Swift.Bool
            @Default(false)
            public let isNonescapable: Swift.Bool
            @Default(false)
            public let isActor: Swift.Bool
            @Default([:])
            public let fields: [Swift.String: Swift.String]
        }
    }
#endif
