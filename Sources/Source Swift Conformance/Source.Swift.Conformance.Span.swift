#if SwiftSyntax
    internal import Source
    internal import Source_Swift

    extension Source.Swift.Conformance {
        struct Span: Hashable {
            let start: Swift.Int
            let end: Swift.Int
        }
    }
#endif
