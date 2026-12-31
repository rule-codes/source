#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift.Vocabulary {
        @Memberwise
        public struct Choice: Sendable, Hashable {
            public let owner: Swift.String
            public let result: Swift.String
        }
    }
#endif
