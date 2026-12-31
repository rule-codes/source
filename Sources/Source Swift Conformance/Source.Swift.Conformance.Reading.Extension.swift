#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance.Reading {
        @Memberwise
        public struct Extension: Sendable, Hashable {
            public let type: Swift.String
            public let protocols: Swift.Set<Swift.String>
            public let sendableWritten: Swift.Bool
            public let written: Swift.String
            @Default([])
            public let classed: Swift.Set<Swift.String>
        }
    }
#endif
