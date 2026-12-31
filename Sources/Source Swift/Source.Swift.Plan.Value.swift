#if SwiftSyntax
    public import Source

    extension Source.Swift.Plan {
        public struct Value: Sendable, Hashable {
            public let name: Swift.String
            public let type: Swift.String
            public let expression: Swift.String
            public let uses: [Swift.String]
            public var maker: Swift.String?
            public var bare: Swift.String?
        }
    }

    extension Source.Swift.Plan.Value {
        public static func bare(_ type: Swift.String) -> Swift.String { "bare \(type)" }
    }
#endif
