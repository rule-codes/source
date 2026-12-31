#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Rename {
        @Memberwise
        public struct Refusal: Swift.Error, Hashable {
            public let site: Source.Swift.Rename.Site
            public let reason: Swift.String
        }
    }
#endif
