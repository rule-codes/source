#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance.Subject {
        public enum Kind: Sendable, Hashable {
            case `struct`
            case `enum`
        }
    }
#endif
