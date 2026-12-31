#if SwiftSyntax
    public import Source

    extension Source.Swift {
        public struct Declaration: Sendable, Hashable {
            public let kind: Kind
            public let owner: Swift.String?
            public let name: Swift.String
            public let parameters: [Parameter]
            public let result: Swift.String?
            public let isOfClass: Swift.Bool
            public let throwing: Swift.Bool
            public let failable: Swift.Bool
            public let stored: Swift.Bool
            public let generics: [Swift.String]
            public let requirements: [Requirement]
            public var refusal: Swift.String?
            public let isMutating: Swift.Bool
            public let isAsync: Swift.Bool
            public let unpacked: Swift.Bool
            public var condition: Swift.String?
            public var module: Swift.String?
            public var isGated = false
            public var isIsolable = false
            public var isToldByResult = false
            public var code = ""
            public var forward: Source.Swift.Forward?
            public var levels: [Swift.String] = []

            public init(
                kind: Kind,
                owner: Swift.String?,
                name: Swift.String,
                parameters: [Parameter],
                result: Swift.String?,
                isOfClass: Swift.Bool = false,
                stored: Swift.Bool = false,
                throwing: Swift.Bool = false,
                failable: Swift.Bool = false,
                generics: [Swift.String] = [],
                requirements: [Requirement] = [],
                refusal: Swift.String? = nil,
                isMutating: Swift.Bool = false,
                isAsync: Swift.Bool = false,
                unpacked: Swift.Bool = false
            ) {
                self.kind = kind
                self.owner = owner
                self.name = name
                self.parameters = parameters
                self.result = result
                self.isOfClass = isOfClass
                self.stored = stored
                self.throwing = throwing
                self.failable = failable
                self.generics = generics
                self.requirements = requirements
                self.refusal = refusal
                self.isMutating = isMutating
                self.isAsync = isAsync
                self.unpacked = unpacked
            }
        }
    }

    extension Source.Swift.Declaration {
        static let isolated = "a member isolated to an actor, called with await"

        static let clause = " where "

        public static func signature(of identity: Swift.String) -> Swift.String {
            guard let range = identity.firstRange(of: clause) else { return identity }
            return Swift.String(identity[..<range.lowerBound])
        }

        func taking(_ parameters: [Source.Swift.Parameter]) -> Self {
            var copy = Self(
                kind: kind,
                owner: owner,
                name: name,
                parameters: parameters,
                result: result,
                isOfClass: isOfClass,
                stored: stored,
                throwing: throwing,
                failable: failable,
                generics: generics,
                requirements: requirements,
                refusal: refusal,
                isMutating: isMutating,
                isAsync: isAsync,
                unpacked: unpacked
            )
            copy.condition = condition
            copy.module = module
            copy.isGated = isGated
            copy.isIsolable = isIsolable
            copy.isToldByResult = isToldByResult
            copy.code = code
            copy.forward = forward
            copy.levels = levels
            return copy
        }

        public static func isPlatform(_ condition: Swift.String) -> Swift.Bool {
            isPlatform(condition, literals: false)
        }

        public static func holds(_ condition: Swift.String) -> Swift.Bool? {
            var rest = Swift.Substring(condition.filter { !$0.isWhitespace })

            func skip() {
                rest = rest.dropFirst()
                while let next = rest.first, next != ")" {
                    if next == "(" { skip() } else { rest = rest.dropFirst() }
                }
                rest = rest.dropFirst()
            }

            func or() -> Swift.Bool? {
                var value = and()
                while rest.hasPrefix("||") {
                    rest = rest.dropFirst(2)
                    let next = and()
                    value = value == true || next == true ? true : value == false && next == false ? false : nil
                }
                return value
            }

            func and() -> Swift.Bool? {
                var value = unary()
                while rest.hasPrefix("&&") {
                    rest = rest.dropFirst(2)
                    let next = unary()
                    value = value == false || next == false ? false : value == true && next == true ? true : nil
                }
                return value
            }

            func unary() -> Swift.Bool? {
                if rest.first == "!" {
                    rest = rest.dropFirst()
                    return unary().map { !$0 }
                }
                if rest.first == "(" {
                    rest = rest.dropFirst()
                    let value = or()
                    rest = rest.dropFirst()
                    return value
                }
                let word = rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                rest = rest.dropFirst(word.count)
                if rest.first == "(" {
                    skip()
                    return nil
                }
                return word == "true" ? true : word == "false" ? false : nil
            }

            return or()
        }

        public var isExcluded: Swift.Bool { condition.flatMap(Self.holds) == false }

        static func isPlatform(_ condition: Swift.String, literals: Swift.Bool, flags: Swift.Bool = false) -> Swift.Bool {
            var rest = Swift.Substring(condition)
            var tests = 0
            while let character = rest.first {
                if character.isWhitespace || "!&|()".contains(character) {
                    rest = rest.dropFirst()
                    continue
                }
                if literals, let literal = ["true", "false"].first(where: rest.hasPrefix),
                    !(rest.dropFirst(literal.count).first.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false)
                {
                    rest = rest.dropFirst(literal.count)
                    tests += 1
                    continue
                }
                guard let test = ["os(", "canImport(", "arch(", "targetEnvironment(", "hasFeature("].first(where: rest.hasPrefix) else {
                    let word = rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                    guard flags, !word.isEmpty, rest.dropFirst(word.count).first != "(" else { return false }
                    rest = rest.dropFirst(word.count)
                    tests += 1
                    continue
                }
                rest = rest.dropFirst(test.count)
                guard let close = rest.firstIndex(of: ")"), rest[..<close].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else {
                    return false
                }
                if test == "hasFeature(", rest[..<close] == "Embedded" { return false }
                rest = rest[rest.index(after: close)...]
                tests += 1
            }
            return tests > 0
        }

        public var spelled: Swift.String {
            let base = owner.map { "\($0)." } ?? ""
            switch kind {
            case .staticProperty, .instanceProperty:
                return base + name

            case .enumCase:
                guard !parameters.isEmpty else { return base + name }
                return base + name + "(" + parameters.map { "\($0.label ?? "_"):" }.joined() + ")"

            case .initializer, .staticFunction, .instanceFunction, .freeFunction:
                let labels = parameters.map { "\($0.label ?? "_"):" }.joined()
                return base + "\(kind == .initializer ? "init" : name)(\(labels))"

            case .instanceSubscript, .staticSubscript:
                return base + "subscript(" + parameters.map { "\($0.label ?? "_"):" }.joined() + ")"

            case .infixOperator, .prefixOperator, .postfixOperator:
                let fixity = kind == .prefixOperator ? "prefix " : kind == .postfixOperator ? "postfix " : ""
                return base + fixity + name + "(" + parameters.map { _ in "_:" }.joined() + ")"
            }
        }

        public var isLiteral: Swift.Bool {
            kind == .initializer && parameters.count == 1 && parameters[0].label?.hasSuffix("Literal") == true
        }

        public var signature: Swift.String {
            untold + told
        }

        var told: Swift.String {
            isToldByResult ? " -> " + Self.stated(result) : ""
        }

        static func stated(_ result: Swift.String?) -> Swift.String {
            result.map { $0 == "()" ? "Void" : $0 } ?? "Void"
        }

        private var untold: Swift.String {
            switch kind {
            case .staticProperty, .instanceProperty, .enumCase, .infixOperator, .prefixOperator, .postfixOperator:
                return spelled

            case .initializer, .staticFunction, .instanceFunction, .freeFunction, .instanceSubscript, .staticSubscript:
                let base = owner.map { "\($0)." } ?? ""
                let called = kind == .initializer ? "init" : kind == .instanceSubscript || kind == .staticSubscript ? "subscript" : name
                let typed = parameters.map { "\($0.label ?? "_"): \($0.isInout ? "inout " : "")\($0.type)" }
                return base + called + "(" + typed.joined(separator: ", ") + ")"
            }
        }

        public var constrained: Swift.String {
            signature + clause
        }

        var clause: Swift.String {
            let required = requirements.compactMap { requirement in
                if let same = requirement.same { return "\(requirement.subject) == \(same)" }
                guard !requirement.protocols.isEmpty else { return nil }
                return "\(requirement.subject): \(requirement.protocols.joined(separator: " & "))"
            }
            return required.isEmpty ? "" : " where " + Swift.Set(required).sorted().joined(separator: ", ")
        }

        static func compared(_ text: Swift.String) -> Swift.String {
            Source.Swift.unqualified(Swift.String(text.filter { $0 != "`" && !$0.isWhitespace }))
        }
    }
#endif
