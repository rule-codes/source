#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public static func needed(
            _ diagnostics: [Source.Swift.Conformance.Diagnostic],
            among subjects: [Source.Swift.Conformance.Subject]
        ) -> Swift.Set<Swift.String> {
            let refused = Swift.Set(diagnostics.compactMap(\.unsendable))
            let closed = subjects.filter { !$0.frozen }
            let witnesses = closed.filter { refused.contains($0.key) }
            guard !witnesses.isEmpty else { return [] }
            let idle = witnesses.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.givers) }
            return Swift.Set(closed.filter { $0.givers.isSubset(of: idle) }.map(\.key))
        }
    }
#endif
