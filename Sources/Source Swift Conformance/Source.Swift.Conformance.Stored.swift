#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Stored: Sendable, Hashable {
            public let owner: Swift.String
            public let names: Swift.Set<Swift.String>
            public let types: [Swift.String]
            public let end: Swift.Int
        }
    }
#endif
