#if SwiftSyntax
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Identity
    public import Source_Swift

    extension Source.Swift.Safety {
        @Memberwise
        public struct Waiver: Sendable, Hashable {
            public let kind: Kind
            public let file: Path::Path
            public let line: Swift.Int
            public let subject: Swift.String
            public let text: Swift.String
            public let identity: Source.Identity
        }
    }
#endif
