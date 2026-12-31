#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift.Vocabulary {
        @Memberwise
        public struct Text: Sendable, Hashable {
            @Default(nil)
            public let label: Swift.String?
            public let text: Swift.String
        }
    }
#endif
