#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift.Plan.Growth {
        @Memberwise
        public struct Written: Sendable, Hashable {
            public let size: Swift.Int
            public let expression: Swift.String
            public let uses: [Swift.String]
            public let setup: [Swift.String]
        }
    }
#endif
