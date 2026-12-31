#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Conformer: Sendable, Hashable {
            public let type: Swift.String
            public let protocols: Swift.Set<Swift.String>
        }
    }
#endif
