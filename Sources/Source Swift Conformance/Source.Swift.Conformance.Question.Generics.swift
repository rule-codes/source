#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance.Question {
        @Memberwise
        public struct Generics: Sendable, Hashable {
            public let parameters: [Swift.String]
            public let constraints: [Swift.String]
        }
    }
#endif
