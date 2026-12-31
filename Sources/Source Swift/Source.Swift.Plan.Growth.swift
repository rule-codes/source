#if SwiftSyntax
    internal import Product_Macro
    public import Cardinal
    public import Source

    extension Source.Swift.Plan {
        @Memberwise
        public struct Growth: Sendable, Hashable {
            public let test: Swift.String
            public let declaration: Swift.String
            public var sizes: [Written]
            public var input: Swift.Int? = nil
            public var inputs: Swift.Int = 1
        }
    }

    extension Source.Swift.Plan.Growth {
        public static let marker = "grows with its input"

        public static let size = 1024

        public static let counts = [size, size << 1, size << 2]
    }

    extension Source.Swift.Plan.Growth {
        public var uses: [Swift.String] {
            var seen: Swift.Set<Swift.String> = []
            return sizes.flatMap(\.uses).filter { seen.insert($0).inserted }
        }

        public mutating func keep(first kept: Cardinal) -> Swift.Bool {
            let count = Swift.Int(clamping: kept.underlying)
            guard count > 1, count < sizes.count else { return false }
            sizes = Swift.Array(sizes.prefix(count))
            return true
        }
    }
#endif
