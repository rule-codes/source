#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public enum Answer: Sendable, Hashable {
            case holds
            case missing
            case unavailable
            case absent
            case unknown(Swift.String)
        }
    }

    extension Source.Swift.Conformance.Answer {
        public static func reading(_ diagnostics: [Source.Swift.Conformance.Diagnostic], question: Source.Swift.Conformance.Question) -> Self? {
            if diagnostics.contains(where: { !$0.error && $0.message.contains(Source.Swift.Conformance.Probe.absent) }) { return .absent }
            let errors = diagnostics.filter(\.error)
            guard let first = errors.first else { return nil }
            if errors.contains(where: { $0.withdraws(question.conformance, of: question.subject.simple) }) { return .unavailable }
            if errors.contains(where: { $0.refuses(question.conformance) }) { return .missing }
            return .unknown(first.message)
        }

        public var broken: Swift.Bool { broken(given: []) }

        public func broken(given types: [Swift.String]) -> Swift.Bool {
            guard case .unknown(let why) = self else { return false }
            let names = types.flatMap { type in
                var written = type
                if let selector = type.firstRange(of: "::") { written = Swift.String(type[selector.upperBound...]) }
                return [written] + Source.Swift.Conformance.parts(written).suffix(1)
            }
            return !Source.Swift.Conformance.Diagnostic.unmet(why, given: names)
        }

        public var spelled: Swift.String {
            switch self {
            case .holds: "holds"
            case .missing: "missing"
            case .unavailable: "unavailable"
            case .absent: "absent"
            case .unknown: "unknown"
            }
        }
    }
#endif
