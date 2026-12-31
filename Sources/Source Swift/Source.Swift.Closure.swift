#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public struct Closure: Sendable, Hashable {
            public let arity: Swift.Int
            public let result: Swift.String
        }
    }
#endif
