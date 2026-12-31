#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public struct Requirement: Sendable, Hashable {
            public let subject: Swift.String
            public let protocols: [Swift.String]
            public let same: Swift.String?
            public let within: [Swift.String]

            public init(subject: Swift.String, protocols: [Swift.String] = [], same: Swift.String? = nil, within: [Swift.String] = []) {
                self.subject = subject
                self.protocols = protocols
                self.same = same
                self.within = within
            }
        }
    }

    extension Source.Swift.Requirement {

        static let unstated = "2"
    }
#endif
