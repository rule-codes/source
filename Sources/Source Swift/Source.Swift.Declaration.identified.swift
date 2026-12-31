#if SwiftSyntax
    public import Source

    extension Source.Swift.Declaration {
        public var identity: Swift.String {
            let isStatic = [.staticFunction, .staticProperty, .staticSubscript].contains(kind)
            return (isStatic ? "static " : "") + Self.identified(typed)
                + (clause.isEmpty ? "" : Self.clause + Self.identified(Swift.String(clause.dropFirst(Self.clause.count))))
        }

        public var labels: Swift.String { Self.identified(spelled) }

        private var typed: Swift.String {
            switch kind {
            case .enumCase, .infixOperator, .prefixOperator, .postfixOperator:
                let spelled = spelled
                guard !parameters.isEmpty, let open = spelled.lastIndex(of: "(") else { return spelled + told }
                let typed = parameters.map { "\(kind == .enumCase ? $0.label ?? "_" : "_"): \($0.isInout ? "inout " : "")\($0.type)" }
                return spelled[..<open] + "(" + typed.joined(separator: ", ") + ")" + told

            default:
                return signature
            }
        }

        static func identified(_ text: Swift.String) -> Swift.String {
            var result = ""
            var rest = Swift.Substring(text)
            while let character = rest.first {
                let isStart = !(result.last.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false)
                if isStart, rest.hasPrefix("(any ") {
                    let inner = rest.dropFirst().prefix { $0 != ")" }
                    let after = rest.dropFirst().dropFirst(inner.count)
                    if !inner.contains("("), after.hasPrefix(")?") {
                        result += identified(Swift.String(inner))
                        rest = after.dropFirst()
                        continue
                    }
                }
                if isStart, rest.hasPrefix("any ") {
                    rest = rest.dropFirst(4)
                    continue
                }
                if !character.isWhitespace, character != "`" { result.append(character) }
                rest = rest.dropFirst()
            }
            return result
        }
    }
#endif
