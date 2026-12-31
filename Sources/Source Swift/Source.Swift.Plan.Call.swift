#if SwiftSyntax
    public import Source

    extension Source.Swift.Plan {
        public struct Call: Sendable, Hashable {
            public let test: Swift.String
            public let expression: Swift.String
            public let expected: Swift.Int
            public let uses: [Swift.String]
            public let declaration: Swift.String
            public let setup: [Swift.String]
            public let forwarded: Swift.String?
            public let allowed: Swift.Int
            public let identity: Swift.String
            public let labels: Swift.String
            public let values: Swift.String

            init(
                test: Swift.String,
                expression: Swift.String,
                expected: Swift.Int,
                uses: [Swift.String],
                declaration: Swift.String,
                setup: [Swift.String] = [],
                forwarded: Swift.String? = nil,
                allowed: Swift.Int = 0,
                identity: Swift.String,
                labels: Swift.String,
                values: Swift.String
            ) {
                self.test = test
                self.expression = expression
                self.expected = expected
                self.uses = uses
                self.declaration = declaration
                self.setup = setup
                self.forwarded = forwarded
                self.allowed = allowed
                self.identity = identity
                self.labels = labels
                self.values = values
            }
        }
    }

    extension Source.Swift.Plan.Call {
        public var written: [Swift.String] { setup + [expression] + (forwarded.map { [$0] } ?? []) }
    }
#endif
