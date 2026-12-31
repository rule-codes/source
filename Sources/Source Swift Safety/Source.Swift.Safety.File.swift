#if SwiftSyntax
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Safety {
        @Memberwise
        public struct File: Sendable, Hashable {
            public let path: Path::Path
            public let text: Swift.String
        }
    }
#endif
