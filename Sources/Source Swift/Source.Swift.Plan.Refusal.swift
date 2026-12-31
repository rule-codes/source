#if SwiftSyntax
    public import Source

    extension Source.Swift.Plan {
        public struct Refusal: Swift.Error, Hashable {
            public let declaration: Swift.String
            public let reason: Swift.String
            public let detail: Swift.String?

            public init(declaration: Swift.String, reason: Swift.String, detail: Swift.String? = nil) {
                self.declaration = declaration
                self.reason = reason
                self.detail = detail
            }
        }
    }

    extension Source.Swift.Plan.Refusal {
        public static let same = "its call is the same as another declaration's, and no standard type tells them apart"
    }
#endif
