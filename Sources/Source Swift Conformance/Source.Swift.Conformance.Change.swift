#if SwiftSyntax
    public import Path
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public enum Change: Sendable, Hashable {
            case removal(Question)
            case addition(Addition)
        }
    }

    extension Source.Swift.Conformance.Change {
        public var subject: Source.Swift.Conformance.Subject {
            switch self {
            case .removal(let question): question.subject
            case .addition(let addition): addition.subject
            }
        }

        public var conformance: Source.Swift.Conformance.Name {
            switch self {
            case .removal(let question): question.conformance
            case .addition(let addition): addition.conformance
            }
        }

        public var spelled: Swift.String {
            switch self {
            case .removal: "removed"
            case .addition: "added"
            }
        }

        public static func text(_ original: Swift.String, file: Path::Path, applying changes: [Self]) -> Swift.String {
            var keys: Swift.Set<Swift.String> = []
            var additions: [Source.Swift.Conformance.Addition] = []
            for change in changes {
                switch change {
                case .removal(let question): keys.insert(question.subject.key)
                case .addition(let addition) where addition.subject.file == file: additions.append(addition)
                case .addition: continue
                }
            }
            var text = original
            if !keys.isEmpty { text = Source.Swift.Conformance.text(removingSendableFrom: text, keys: keys, emptied: .removed) }
            if !additions.isEmpty { text = Source.Swift.Conformance.Addition.appended(additions, to: text).text }
            return text
        }
    }
#endif
