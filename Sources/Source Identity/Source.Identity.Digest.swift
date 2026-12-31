#if SwiftSyntax
    public import Source

    extension Source.Identity {
        public struct Digest: Sendable, Hashable {
            public let rawValue: Swift.String

            public init(_ text: Swift.String) {
                self.rawValue = text
            }
        }
    }

    extension Source.Identity.Digest: Swift.ExpressibleByStringLiteral {
        public init(stringLiteral value: Swift.String) {
            self.init(value)
        }
    }

    extension Source.Identity.Digest: Swift.CustomStringConvertible {
        public var description: Swift.String { rawValue }
    }
#endif
