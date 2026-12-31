#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public enum Flag: Sendable, Hashable {
            case accepted
            case rejected
        }
    }
#endif
