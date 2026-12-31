#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Question: Sendable, Hashable {
            public let subject: Subject
            public let conformance: Name
            public let type: Swift.String
            @Default(nil)
            public let generics: Generics?
        }
    }
#endif
