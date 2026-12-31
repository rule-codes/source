#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public enum Emptied: Sendable, Hashable {
            case kept
            case removed
        }
    }
#endif
