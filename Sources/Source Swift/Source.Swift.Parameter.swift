#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift {
        @Memberwise
        public struct Parameter: Sendable, Hashable {
            public let label: Swift.String?
            public let type: Swift.String
            public let defaulted: Swift.Bool
            @Default(nil)
            public let closure: Closure?
            @Default(false)
            public let isInout: Swift.Bool
        }
    }
#endif
