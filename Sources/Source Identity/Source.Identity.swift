#if SwiftSyntax
    internal import Byte
    internal import NIST_FIPS_180
    internal import Product_Macro
    public import Source

    extension Source {
        @Memberwise
        public struct Identity: Sendable, Hashable {
            public let name: Swift.String
            public let digest: Source.Identity.Digest
        }
    }

    extension Source.Identity {
        public init(_ parts: [Swift.String], code: [Swift.String]) {
            let bytes = code.joined(separator: "\u{0}").utf8.map(Byte.init(_:))
            self.init(
                name: parts.filter { !$0.isEmpty }.joined(separator: " "),
                digest: .init(Swift.String(NIST.FIPS.`180`.SHA256.digest(bytes).hex.prefix(16)))
            )
        }
    }
#endif
