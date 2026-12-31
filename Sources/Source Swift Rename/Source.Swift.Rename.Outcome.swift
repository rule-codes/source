#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Rename {
        @Memberwise
        public struct Outcome: Sendable, Hashable {
            public let text: Swift.String
            public let applied: [Source.Swift.Rename.Site]
            public let refused: [Source.Swift.Rename.Refusal]
        }
    }
#endif
