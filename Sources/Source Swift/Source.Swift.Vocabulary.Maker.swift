#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift.Vocabulary {
        @Memberwise
        public struct Maker: Sendable, Hashable {
            public let expression: Swift.String
            @Default([])
            public let imports: [Swift.String]
        }
    }

    extension Source.Swift.Vocabulary.Maker {
        public static let type = "$0"

        func making(_ type: Swift.String) -> Swift.String { Source.Swift.replacing(Self.type, with: type, in: expression) }
    }
#endif
