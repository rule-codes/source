#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public struct Forward: Sendable, Hashable {
            public let receiver: Swift.String?
            public let parts: [Part]
            public let takesFunction: Swift.Bool
        }
    }
#endif
