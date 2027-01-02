#if SwiftSyntax
    public import Source
    internal import Standard_Library_Extensions

    private struct Planner {
        let declarations: [Source.Swift.Declaration]
        let shapes: [Swift.String: Source.Swift.Shape]
        let types: Source.Swift.Types
        var excluded: Swift.Set<Swift.String> = []
        var spent: Swift.Set<Swift.String> = []
        var values: [Source.Swift.Plan.Value] = []
        var made: [Swift.String: Swift.String] = [:]
        var imports: Swift.Set<Swift.String> = []
        let owners: Swift.Set<Swift.String>
        let known: Swift.Set<Swift.String>
        let sources: [Swift.String: [Source.Swift.Declaration]]
        let declared: Swift.Set<Swift.String>
        var boxing: Swift.Set<Swift.String> = []
        var building: Swift.Set<Swift.String> = []
        var makers: [Swift.String: [Source.Swift.Declaration]]?
        let given: [Swift.String: (type: Swift.String, expression: Swift.String)]
        let lookup = Lookup()
        let names: Source.Swift.Declaration.Names
        let vocabulary: Source.Swift.Vocabulary
        var size: Swift.Int?
        var sizedParameters = 0
        var growing: Swift.Int?
        var unsizable: Swift.String?

        init(declarations all: [Source.Swift.Declaration], types: Source.Swift.Types, vocabulary: Source.Swift.Vocabulary = .init()) {
            var canonical: [Swift.String: Swift.String] = [:]
            func home(_ type: Swift.String) -> Swift.String {
                if let found = canonical[type] { return found }
                let found = types.canonical(Planner.key(of: type))
                canonical[type] = found
                return found
            }
            func isolated(_ declaration: Source.Swift.Declaration) -> Source.Swift.Declaration {
                guard declaration.isIsolable, declaration.refusal == nil, let owner = declaration.owner,
                    types.shapes[home(owner)]?.isActor == true
                else { return declaration }
                var copy = declaration
                copy.refusal = Source.Swift.Declaration.isolated
                return copy
            }
            let declarations = all.filter { !$0.isExcluded }.map(isolated)
            self.declarations = declarations
            self.shapes = types.shapes
            self.types = types
            let spelled = Swift.Set(declarations.compactMap { $0.owner.map { Planner.key(of: $0) } })
            self.owners = Swift.Set(spelled.map(types.canonical))
            self.known = Swift.Set(types.declarations.compactMap { $0.owner.map(home) }).subtracting(owners)
            self.sources = Swift.Dictionary(grouping: declarations + types.declarations.filter { !$0.isExcluded }.map(isolated)) {
                $0.owner.map(home) ?? ""
            }
            var given: [Swift.String: (type: Swift.String, expression: Swift.String)] = [:]
            for (type, expression) in types.values { given[Source.Swift.plain(type)] = (type, expression) }
            self.given = given
            let extended = self.owners.union(self.known).filter { types.aliases[Source.Swift.plain($0)] == nil }
            self.declared = Swift.Set(extended.union(types.shapes.keys).map { Source.Swift.plain($0) })
            self.names = .init(declarations)
            self.vocabulary = vocabulary
        }
    }

    private final class Lookup {
        var texts: [Swift.String: Swift.String] = [:]
        var owners: [Swift.String: Swift.String?]?
        var known: [Swift.String: Swift.String?]?
        var shared: Swift.Set<Swift.String>?
        var inherited: Swift.Set<Swift.String>?
        var conforming: [Swift.String: [Source.Swift.Conformance]]?
        var candidates: [Swift.String: Source.Swift.Standard.Candidate]?
        var conformers: [Source.Swift.Standard.Candidate]?
        var members: [Swift.String: [(member: Swift.String, type: Swift.String, levels: [Swift.String])]]?
    }

    private struct Reason: Swift.Error {
        let text: Swift.String
    }

    private struct Level: Equatable {
        private var count = 0
    }

    extension Level {
        var isInside: Swift.Bool { count > 0 }

        var next: Self {
            var next = self
            next.enter()
            return next
        }

        func isBelow(_ limit: Swift.Int) -> Swift.Bool { count < limit }

        mutating func enter() { count += 1 }

        mutating func leave() { count -= 1 }
    }

    private struct Binding {
        var types: [Swift.String: Swift.String] = [:]
        var associated: [Swift.String: [Swift.String: Swift.String]] = [:]
        var owner: Swift.String?
        var isProtocol = false
        var protocolName: Swift.String?
    }

    extension Binding {
        static let seal = "Sealed::"

        var sealed: Self {
            var copy = self
            for parameter in types.keys { copy.types[parameter] = Self.seal + parameter }
            for (parameter, members) in associated {
                for member in members.keys { copy.associated[parameter]?[member] = "\(Self.seal)\(parameter).\(member)" }
            }
            guard let owner else { return copy }
            if isProtocol {
                copy.owner = copy.types["Self"]
                return copy
            }
            let seals = Swift.Dictionary(
                types.sorted { $0.key < $1.key }.map { (Source.Swift.normalized($0.value), Self.seal + $0.key) },
                uniquingKeysWith: { first, _ in first }
            )
            let components = Planner.components(of: owner).map { component in
                let (name, arguments) = Planner.stripped(component)
                guard !arguments.isEmpty else { return component }
                let sealed = arguments.compactMap { seals[Source.Swift.normalized($0)] }
                return "\(name)<\(sealed.joined(separator: ", "))>"
            }
            copy.owner = components.joined(separator: ".")
            return copy
        }

        func unsealed(_ type: Swift.String) -> Swift.String {
            guard type.contains(Self.seal) else { return type }
            return Planner.substitute(type, bases: true) { path in
                guard path.hasPrefix(Self.seal) else { return nil }
                return named(Swift.String(path.dropFirst(Self.seal.count)))
            }
        }

        func named(_ written: Swift.String) -> Swift.String? {
            let name = Swift.String(written.prefix { $0 != "." })
            let member = Swift.String(written.dropFirst(name.count + 1))
            return types[name].map { associated[name]?[member] ?? $0 + written.dropFirst(name.count) }
        }
    }

    private struct Gathered {
        var protocols: Swift.Set<Swift.String> = []
        var associated: [Swift.String: Swift.String] = [:]
        var needs: [Swift.String: Swift.Set<Swift.String>] = [:]
    }

    private struct Written {
        var expression: Swift.String
        var uses: [Swift.String]
        var expected: Swift.Int
        var setup: [Swift.String]
        var forwarded: Swift.String?
        var allowed: Swift.Int
        var owner: Swift.String
    }

    extension Source.Swift {
        public static func plan(_ declarations: [Declaration], shapes: [Swift.String: Shape] = [:], vocabulary: Vocabulary = .init()) -> Plan {
            plan(declarations, types: .init(shapes: shapes), vocabulary: vocabulary)
        }

        public static func plan(_ declarations: [Declaration], types: Types, vocabulary: Vocabulary = .init(), spent: Swift.Set<Swift.String> = []) -> Plan {
            var planner = Planner(declarations: distinguishing(results: declarations), types: types, vocabulary: vocabulary)
            planner.spent = spent
            return planner.plan()
        }

        static func conformers(_ declarations: [Declaration], types: Types) -> [Swift.String] {
            Planner(declarations: declarations, types: types).conformers.map(\.spelled)
        }

        static func expected(kind: Declaration.Kind, isOfClass: Swift.Bool, result: Swift.String?) -> Swift.Int {
            if kind == .initializer, isOfClass { return 1 }
            guard let result = result.map(Self.normalized) else { return 0 }
            return made(result)
        }

        static func bound(_ expected: Swift.Int) -> Swift.String {
            switch expected {
            case 0: "no allocation"
            case 1: "at most one allocation"
            default: "at most \(expected) allocations"
            }
        }

        static func made(_ type: Swift.String) -> Swift.Int { makes(type).count }

        private static func makes(_ type: Swift.String) -> [Swift.String] {
            let trimmed = Source.Swift.unqualified(type).trimmed
            if trimmed == "String" { return [trimmed] }
            if trimmed.hasPrefix("["), trimmed.hasSuffix("]") {
                let elements = Planner.split(Swift.String(trimmed.dropFirst().dropLast()), on: ":").suffix(1)
                return [trimmed] + elements.filter { $0.hasPrefix("[") }.flatMap(makes)
            }
            if trimmed.hasPrefix("[") { return [trimmed] }
            if trimmed == "Mirror" { return Swift.Array(repeating: trimmed, count: 4) }
            for prefix in ["Array<", "ContiguousArray<", "Set<", "Dictionary<"] where trimmed.hasPrefix(prefix) { return [trimmed] }
            if trimmed.hasSuffix("?") { return makes(Swift.String(trimmed.dropLast())) }
            for (open, close) in [("Optional<", ">"), ("Result<", ">"), ("(", ")")] {
                guard trimmed.hasPrefix(open), trimmed.hasSuffix(close),
                    let parts = Self.parts(Swift.String(trimmed.dropFirst(open.count).dropLast()))
                else { continue }
                return open == "(" ? parts.map(Self.unlabeled).flatMap(makes) : parts.prefix(1).flatMap(makes)
            }
            return []
        }

        static func parts(_ list: Swift.String) -> [Swift.String]? {
            var parts: [Swift.String] = []
            var part = ""
            var level = Level()
            var previous: Character?
            for character in list {
                defer { previous = character }
                switch character {
                case ">" where previous == "-":
                    break

                case "<", "[", "(":
                    level.enter()

                case ">", "]", ")":
                    guard level != Level() else { return nil }
                    level.leave()

                case "," where level == Level():
                    parts.append(part)
                    part = ""
                    continue

                default:
                    break
                }
                part.append(character)
            }
            parts.append(part)
            return level == Level() ? parts : nil
        }

        static func unlabeled(_ part: Swift.String) -> Swift.String {
            let trimmed = part.drop(while: \.isWhitespace)
            let label = trimmed.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            let rest = trimmed.dropFirst(label.count)
            guard !label.isEmpty, rest.first == ":", rest.dropFirst().first != ":" else { return part }
            return Swift.String(rest.dropFirst())
        }

        static func normalized(_ type: Swift.String) -> Swift.String {
            guard type.utf8.contains(Swift.UInt8(ascii: "w")) else { return type }
            return type.replacing("Swift::", with: "").replacing("Swift.", with: "")
        }

        static let standardNames: Swift.Set<Swift.String> = [
            "Int", "Int8", "Int16", "Int32", "Int64", "Int128", "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "UInt128",
            "Double", "Float", "Float16", "Float80", "Bool", "Void", "String", "Substring", "Character", "StaticString", "Unicode", "Array",
            "ContiguousArray", "ArraySlice", "Set", "Dictionary", "Optional", "Result", "Range", "ClosedRange", "Never",
            "Hasher", "SystemRandomNumberGenerator", "CancellationError", "Slice", "IndexingIterator", "Error",
        ]

        public static func qualified(_ type: Swift.String) -> Swift.String {
            var rest = Planner.masked(type)
            var result = ""
            var before: Swift.Character?
            while let next = rest.first {
                let run = next.shown.isLetter || next.shown == "_" ? rest.prefix { $0.shown.isLetter || $0.shown.isNumber || $0.shown == "_" } : []
                guard !run.isEmpty else {
                    result.append(next.written)
                    before = next.written
                    rest = rest.dropFirst()
                    continue
                }
                rest = rest.dropFirst(run.count)
                let word = Swift.String(run.map(\.written))
                let selector = rest.prefix(2).map(\.written) == [":", ":"]
                let qualifies = standardNames.contains(word) && before != "." && before != ":" && before != "`" && !selector
                result += qualifies ? "Swift.\(word)" : word
            }
            return result
        }

        public static func unqualified(_ type: Swift.String) -> Swift.String {
            guard type.utf8.contains(Swift.UInt8(ascii: ":")) else { return normalized(type) }
            var result = ""
            var rest = type[...]
            while let selector = rest.firstRange(of: "::") {
                let before = rest[..<selector.lowerBound]
                result += before.dropLast(before.reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" }.count)
                rest = rest[selector.upperBound...]
            }
            return normalized(result + rest)
        }
    }

    extension Planner {

        mutating func plan() -> Source.Swift.Plan {
            var calls: [Source.Swift.Plan.Call] = []
            var refusals: [Source.Swift.Plan.Refusal] = []
            var expressions: [Swift.String: Source.Swift.Declaration] = [:]
            var tests: Swift.Set<Swift.String> = []
            var counted: [(declaration: Source.Swift.Declaration, avoiding: Swift.Set<Swift.String>)] = []
            for declaration in declarations where declaration.kind != .enumCase && !declaration.stored {
                if let reason = declaration.refusal {
                    refusals.append(.init(declaration: entry(declaration), reason: reason))
                    continue
                }
                var outcome = call(for: declaration)
                var avoiding: Swift.Set<Swift.String> = []
                if case .success(let written) = outcome, let other = expressions[written.key] {
                    outcome = distinct(declaration, from: other)
                    if let theirs = other.owner.flatMap({ frame(of: $0).protocolName }) { avoiding = [theirs] }
                    if case .success(let again) = outcome, expressions[again.key] != nil {
                        outcome = .failure(same(declaration, as: other))
                    }
                }
                switch outcome {
                case .failure(let refusal):
                    refusals.append(refusal)

                case .success(let written):
                    let (expression, expected) = (written.expression, written.expected)
                    expressions[written.key] = declaration
                    counted.append((declaration, avoiding))
                    let more = written.allowed == 0 ? "" : " and one more"
                    let bound = written.forwarded == nil ? Source.Swift.bound(expected) : "no more allocations than the call it forwards to\(more)"
                    let base = "\(declaration.spelled.filter { $0 != "`" }) makes \(bound)"
                    var test = base
                    var index = 2
                    while !tests.insert(test).inserted {
                        test = "\(base) \(index)"
                        index += 1
                    }
                    calls.append(
                        .init(
                            test: test,
                            expression: expression,
                            expected: expected,
                            uses: written.uses,
                            declaration: entry(declaration),
                            setup: written.setup,
                            forwarded: written.forwarded,
                            allowed: written.allowed,
                            identity: declaration.identity,
                            labels: declaration.labels,
                            values: ([Source.Swift.unqualified(written.owner)] + written.uses.map { text(of: $0) }).joined(separator: "; ")
                        )
                    )
                }
            }
            let (growth, unsized) = growth(of: counted, tests: &tests)
            return .init(values: values, calls: calls, refusals: refusals, imports: imports.sorted(), growth: growth, unsized: unsized)
        }

        mutating func growth(
            of counted: [(declaration: Source.Swift.Declaration, avoiding: Swift.Set<Swift.String>)],
            tests: inout Swift.Set<Swift.String>
        ) -> (growth: [Source.Swift.Plan.Growth], unsized: [Source.Swift.Plan.Refusal]) {
            var grown: [Source.Swift.Plan.Growth] = []
            var unsized: [Source.Swift.Plan.Refusal] = []
            let saved = excluded
            defer { excluded = saved }
            for (declaration, avoiding) in counted where !declaration.isLiteral {
                excluded = avoiding
                guard let written = sizes(of: declaration) else {
                    if let reason = unsizable { unsized.append(.init(declaration: entry(declaration), reason: reason)) }
                    continue
                }
                let inputs = sizedParameters
                let base = declaration.spelled.filter { $0 != "`" } + " \(Source.Swift.Plan.Growth.marker)"
                var test = base
                var index = 2
                while !tests.insert(test).inserted {
                    test = "\(base) \(index)"
                    index += 1
                }
                grown.append(.init(test: test, declaration: entry(declaration), sizes: written, inputs: inputs))
                guard inputs > 1 else { continue }
                for input in 0..<inputs {
                    if let alone = sizes(of: declaration, alone: input) {
                        grown.append(.init(test: "\(test) \(input + 1) alone", declaration: entry(declaration), sizes: alone, input: input, inputs: inputs))
                    }
                }
            }
            return (grown, unsized)
        }

        private mutating func sizes(of declaration: Source.Swift.Declaration, alone: Swift.Int? = nil) -> [Source.Swift.Plan.Growth.Written]? {
            var written: [Source.Swift.Plan.Growth.Written] = []
            unsizable = nil
            growing = alone
            defer { (size, growing) = (nil, nil) }
            for count in Source.Swift.Plan.Growth.counts {
                (size, sizedParameters) = (count, 0)
                guard case .success(let result) = call(for: declaration), sizedParameters > 0 else { return nil }
                written.append(.init(size: count, expression: result.expression, uses: result.uses, setup: result.setup))
            }
            return written
        }

        mutating func distinct(
            _ declaration: Source.Swift.Declaration,
            from other: Source.Swift.Declaration
        ) -> Swift.Result<Written, Source.Swift.Plan.Refusal> {
            let refusal = same(declaration, as: other)
            guard let mine = declaration.owner.flatMap({ frame(of: $0).protocolName }),
                let theirs = other.owner.flatMap({ frame(of: $0).protocolName }), mine != theirs
            else { return .failure(refusal) }
            let saved = excluded
            excluded = [theirs]
            defer { excluded = saved }
            guard case .success(let written) = call(for: declaration) else { return .failure(refusal) }
            return .success(written)
        }

        func same(_ declaration: Source.Swift.Declaration, as other: Source.Swift.Declaration) -> Source.Swift.Plan.Refusal {
            .init(
                declaration: entry(declaration),
                reason: Source.Swift.Plan.Refusal.same,
                detail: entry(other)
            )
        }

        mutating func call(for declaration: Source.Swift.Declaration) -> Swift.Result<Written, Source.Swift.Plan.Refusal> {
            let binding: Binding
            let opened = opened(distinguished(closed(declaration)))
            switch bind(opened) {
            case .success(let bound): binding = bound
            case .failure(let reason): return .failure(.init(declaration: entry(declaration), reason: reason.text))
            }
            let rewrite = rewriting(opened, binding: binding)
            let isOperator = [.infixOperator, .prefixOperator, .postfixOperator].contains(declaration.kind)
            guard
                let made = arguments(
                    for: opened.parameters,
                    rewrite: rewrite,
                    depth: Level(),
                    avoiding: nil,
                    labeled: !isOperator,
                    call: true,
                    constant: declaration.code.contains("requires_constant_orderings")
                )
            else {
                let missing = opened.parameters.first { !$0.defaulted && $0.closure == nil && value(probing: rewrite($0.type)) == nil }
                return .failure(.init(declaration: entry(declaration), reason: "no value for a parameter of type \(missing.map { rewrite($0.type) } ?? "a closure's result")"))
            }
            let arguments = made.arguments
            let list = arguments.joined(separator: ", ")
            let named = declaration.owner ?? ""
            let owner = selecting(binding.owner ?? named)
            let attempt = (declaration.throwing ? "try? " : "") + (declaration.isAsync ? "await " : "")
            let result = declaration.kind == .initializer ? owner : declaration.result.map(rewrite)
            if declaration.kind != .initializer, let result, isNonescapable(result) {
                return .failure(.init(declaration: entry(declaration), reason: "returns a nonescapable value, which a count cannot keep"))
            }
            let isOfClass = declaration.isOfClass || declaration.owner.flatMap { shapes[Planner.key(of: $0)]?.isClass } == true
            let expected = Source.Swift.expected(kind: declaration.kind, isOfClass: isOfClass, result: result)
            var uses = made.uses
            var setup = made.setup
            var expression: Swift.String
            switch declaration.kind {
            case .initializer:
                expression = "\(attempt)\(owner)(\(list))"

            case .staticFunction:
                expression = "\(attempt)\(owner).\(declaration.name)(\(list))"

            case .staticProperty, .enumCase:
                expression = "\(attempt)\(owner).\(declaration.name)"

            case .freeFunction:
                expression = "\(attempt)\(declaration.name)(\(list))"

            case .instanceFunction, .instanceProperty, .instanceSubscript:
                guard let receiver = value(of: owner, depth: Level()) else {
                    return .failure(.init(declaration: entry(declaration), reason: "no value of \(named) to call it on"))
                }
                var base = "Self.\(receiver)"
                if declaration.isMutating {
                    setup.insert("var copy = Self.\(receiver)", at: 0)
                    base = "copy"
                }
                switch declaration.kind {
                case .instanceFunction: expression = "\(attempt)\(base).\(declaration.name)(\(list))"
                case .instanceSubscript: expression = "\(attempt)\(base)[\(list)]"
                default: expression = "\(attempt)\(base).\(declaration.name)"
                }
                uses = [receiver] + uses

            case .staticSubscript:
                expression = "\(attempt)\(owner)[\(list)]"

            case .infixOperator:
                guard arguments.count == 2 else { return .failure(.init(declaration: entry(declaration), reason: "an operator with defaulted operands")) }
                expression = "\(attempt)(\(arguments[0]) \(declaration.name) \(arguments[1]))"

            case .prefixOperator:
                guard arguments.count == 1 else { return .failure(.init(declaration: entry(declaration), reason: "an operator with defaulted operands")) }
                expression = "\(attempt)(\(declaration.name)\(arguments[0]))"

            case .postfixOperator:
                guard arguments.count == 1 else { return .failure(.init(declaration: entry(declaration), reason: "an operator with defaulted operands")) }
                expression = "\(attempt)(\(arguments[0])\(declaration.name))"
            }
            let written = declaration.isToldByResult ? Source.Swift.Declaration.stated(declaration.result) : declaration.result
            let isUntold = declaration.isToldByResult || !declaration.generics.isEmpty && result != nil && result != "Void" && result != "()"
            if isUntold, let written, !Planner.isOpaque(written) {
                let result = Source.Swift.qualified(rewrite(reachable(written, declaration: declaration, binding: binding)))
                expression = declaration.throwing || declaration.failable ? "((\(expression)) as \(result)?)" : "(\(expression) as \(result))"
            }
            var forwarded: Swift.String?
            var allowed = 0
            if let sent = forwarding(declaration, as: opened.parameters, passing: arguments, result: result, rewrite: rewrite) {
                forwarded = attempt + sent.expression
                uses += sent.uses
                if declaration.forward?.takesFunction == true, !declaration.generics.isEmpty { allowed = 1 }
            }
            return .success(.init(expression: expression, uses: uses, expected: expected, setup: setup, forwarded: forwarded, allowed: allowed, owner: owner))
        }

        mutating func forwarding(
            _ declaration: Source.Swift.Declaration,
            as parameters: [Source.Swift.Parameter],
            passing arguments: [Swift.String],
            result: Swift.String?,
            rewrite: (Swift.String) -> Swift.String
        ) -> (expression: Swift.String, uses: [Swift.String])? {
            guard let forward = declaration.forward, let owner = declaration.owner else { return nil }
            var fields: [Swift.String: Swift.String] = [:]
            if let name = forward.receiver {
                guard let stored = shapes[types.canonical(Planner.key(of: owner))]?.fields,
                    let receiver = stored[name].map(rewrite), maker(conforming: expanded(receiver) ?? receiver) != nil
                else { return nil }
                fields = stored
            } else {
                guard let choice = vocabulary.choice, Planner.key(of: owner) == choice.owner,
                    declaration.result.map(Source.Swift.unqualified)?.hasPrefix("\(choice.result)<") == true
                else { return nil }
            }
            let passed = zip(Self.passed(parameters), arguments).reduce(into: [Swift.Int: Swift.String]()) { passed, pair in
                let ((place, parameter), argument) = pair
                passed[place] = Swift.String(argument.dropFirst(Self.label(of: parameter).count))
            }
            var uses: [Swift.String] = []
            var expression = ""
            for part in forward.parts {
                switch part {
                case .text(let text):
                    expression += text

                case .stored(let name):
                    guard let type = fields[name].map(rewrite), let value = value(of: type, depth: Level()) else { return nil }
                    uses.append(value)
                    expression += "Self.\(value)"

                case .parameter(let place, let fallback):
                    let taken = parameters.element(at: place)
                    let type = forward.receiver == nil ? taken.map { Source.Swift.qualified(rewrite($0.type)) } : nil
                    let typed = fallback.map { fallback in type.map { "(\(fallback) as \($0))" } ?? fallback }
                    expression += [passed[place], typed].compactMap { $0 }.prefix(1).joined()

                case .produced(let place):
                    let closure = parameters.element(at: place)?.closure
                    guard let made = closure.map({ rewrite($0.result) }), let value = value(of: made, depth: Level().next) else { return nil }
                    uses.append(value)
                    expression += "Self.\(value)"

                case .result:
                    expression += [result].compactMap { $0 }.map(Source.Swift.qualified).joined()
                }
            }
            return (forward.receiver == nil ? "Self.apart { \(expression) }" : expression, uses)
        }

        func maker(conforming type: Swift.String) -> Source.Swift.Vocabulary.Maker? {
            guard !vocabulary.conformers.isEmpty else { return nil }
            let full = types.canonical(Planner.key(of: type))
            guard shapes[full]?.parameters.isEmpty == true else { return nil }
            return conformed(by: [full]).sorted().lazy.compactMap { vocabulary.conformers[Source.Swift.unqualified($0)] }.first
        }

        mutating func known(value written: Swift.String) -> Swift.String? {
            guard let maker = vocabulary.values[Source.Swift.unqualified(written)] else { return nil }
            imports.formUnion(maker.imports)
            return made(Source.Swift.normalized(written), type: written, expression: maker.making(written), uses: [])
        }

        mutating func known(conforming written: Swift.String) -> Swift.String? {
            guard let maker = maker(conforming: written) else { return nil }
            imports.formUnion(maker.imports)
            return made(Source.Swift.normalized(written), type: written, expression: maker.making(written), uses: [])
        }

        mutating func arguments(
            for parameters: [Source.Swift.Parameter],
            rewrite: (Swift.String) -> Swift.String,
            depth: Level,
            avoiding: Swift.String?,
            labeled: Swift.Bool = true,
            call: Swift.Bool = false,
            constant: Swift.Bool = false,
            length: Swift.Int? = nil
        ) -> (arguments: [Swift.String], uses: [Swift.String], setup: [Swift.String])? {
            var uses: [Swift.String] = []
            var arguments: [Swift.String] = []
            var setup: [Swift.String] = []
            for (_, parameter) in Self.passed(parameters) {
                let label = labeled ? Self.label(of: parameter) : ""
                if let closure = parameter.closure {
                    let result = rewrite(closure.result)
                    let head = closure.arity < 1 ? "" : " " + Swift.Array(repeating: "_", count: closure.arity).joined(separator: ", ") + " in"
                    if result == "Void" || result == "()" {
                        arguments.append("\(label){\(head) }")
                        continue
                    }
                    guard let name = value(of: result, depth: depth.next) else { return nil }
                    uses.append(name)
                    arguments.append("\(label){\(head) Self.\(name) }")
                    continue
                }
                let type = rewrite(parameter.type)
                if let avoiding, own(Planner.key(of: expanded(type) ?? type)) == avoiding { return nil }
                var chosen: Swift.String?
                if let length, Planner.isArray(type), case .name(let name) = sized(type, count: length, depth: depth) { chosen = name }
                if call, let count = size, depth == Level() {
                    let grows = growing.map { $0 == sizedParameters } ?? true
                    switch sized(type, count: grows ? count : Source.Swift.Plan.Growth.size, depth: depth) {
                    case .not: break

                    case .name(let name):
                        chosen = name
                        sizedParameters += 1

                    case .cannot(let reason): unsizable = unsizable ?? reason
                    }
                }
                guard let name = chosen ?? value(of: type, depth: depth) else { return nil }
                uses.append(name)
                if parameter.isInout {
                    guard call else { return nil }
                    let variable = "argument\(setup.count + 1)"
                    let room = Planner.isArray(type) ? "; \(variable).reserveCapacity(4096)" : ""
                    setup.append("var \(variable) = Self.\(name)\(room)")
                    arguments.append(labeled ? "\(label)&\(variable)" : variable)
                    continue
                }
                if constant, Planner.key(of: type).hasSuffix("Ordering"), let written = value(named: name)?.expression {
                    arguments.append("\(label)\(written)")
                    continue
                }
                arguments.append("\(label)Self.\(name)")
            }
            return (arguments, uses, setup)
        }

        static func passed(_ parameters: [Source.Swift.Parameter]) -> [(place: Swift.Int, parameter: Source.Swift.Parameter)] {
            var isUnlabeledNext = false
            let passed = parameters.enumerated().reversed().filter { _, parameter in
                guard !parameter.defaulted else { return parameter.label == nil && isUnlabeledNext }
                isUnlabeledNext = parameter.label == nil
                return true
            }
            return passed.reversed().map { ($0.offset, $0.element) }
        }

        static func label(of parameter: Source.Swift.Parameter) -> Swift.String { parameter.label.map { "\($0): " } ?? "" }

        func closed(_ declaration: Source.Swift.Declaration) -> Source.Swift.Declaration {
            let generics = declaration.generics + (declaration.owner.map { frame(of: $0).components.flatMap(\.parameters) } ?? [])
            let parameters = declaration.parameters.map { parameter in
                guard parameter.defaulted, let result = parameter.closure?.result, result.hasSuffix("?"),
                    generics.contains(Swift.String(result.dropLast()))
                else { return parameter }
                return .init(label: parameter.label, type: parameter.type, defaulted: false, closure: parameter.closure, isInout: parameter.isInout)
            }
            return parameters == declaration.parameters ? declaration : declaration.taking(parameters)
        }

        func distinguished(_ declaration: Source.Swift.Declaration) -> Source.Swift.Declaration {
            guard [.initializer, .staticFunction, .instanceFunction, .freeFunction].contains(declaration.kind) else { return declaration }
            let owner = declaration.owner.map { types.canonical(Planner.key(of: $0)) } ?? ""
            let labels = declaration.parameters.map { $0.label ?? "_" }
            let required = declaration.parameters.filter { !$0.defaulted }.map { $0.label ?? "_" }
            let rivals = [owner].compactMap { sources[$0] }.joined().filter { other in
                other.kind == declaration.kind && other.name == declaration.name
                    && other.parameters.filter { !$0.defaulted }.map { $0.label ?? "_" } == required
                    && other.parameters.map { $0.label ?? "_" } != labels
            }
            var unsettled = rivals.map { Swift.Set($0.parameters.map { $0.label ?? "_" }) }
            var parameters = declaration.parameters
            for position in parameters.indices where parameters[position].defaulted {
                let parameter = parameters[position]
                guard let label = parameter.label else { continue }
                let rivals = unsettled.count
                unsettled.removeAll { !$0.contains(label) }
                guard unsettled.count < rivals else { continue }
                parameters[position] = .init(label: label, type: parameter.type, defaulted: false, isInout: parameter.isInout)
            }
            return parameters == declaration.parameters ? declaration : declaration.taking(parameters)
        }

        mutating func value(probing type: Swift.String) -> Swift.String? {
            let saved = (values, made)
            defer { (values, made) = saved }
            return value(of: type, depth: Level())
        }
    }

    extension Planner {
        func frame(
            of owner: Swift.String
        ) -> (
            components: [(name: Swift.String, parameters: [Swift.String], given: [Swift.String])],
            requirements: [Source.Swift.Requirement],
            protocolName: Swift.String?
        ) {
            var normalized = Source.Swift.unqualified(owner)
            let standard = owner.hasPrefix("Swift::") || owner.hasPrefix("Swift.") || shapes[normalized] == nil
            if Source.Swift.Standard.protocols.contains(normalized), standard {
                return (components: [], requirements: [.init(subject: "Self", protocols: [normalized])], protocolName: normalized)
            }
            let (base, arguments) = Planner.stripped(normalized)
            if let primaries = Source.Swift.Standard.primaries[base], primaries.count == arguments.count, shapes[base] == nil {
                let same = Swift.zip(primaries, arguments).map { Source.Swift.Requirement(subject: "Self.\($0)", same: $1.trimmed) }
                return (components: [], requirements: [.init(subject: "Self", protocols: [base])] + same, protocolName: base)
            }
            if let own = resolve(protocol: owner, from: nil), types.protocols[own] != nil {
                return (components: [], requirements: [.init(subject: "Self", protocols: [own])], protocolName: own)
            }
            normalized = types.canonical(normalized)
            var components: [(name: Swift.String, parameters: [Swift.String], given: [Swift.String])] = []
            var requirements: [Source.Swift.Requirement] = []
            var path = ""
            for component in Planner.components(of: normalized) {
                let (name, given) = Planner.stripped(component)
                path = path.isEmpty ? name : "\(path).\(name)"
                let shape = shapes[path] ?? (components.isEmpty ? Source.Swift.Standard.generics[path] : nil)
                let parameters = shape?.parameters ?? []
                requirements += shape?.requirements ?? []
                if given.count == parameters.count {
                    for (parameter, argument) in zip(parameters, given) { requirements.append(.init(subject: parameter, same: argument)) }
                }
                components.append((name, parameters, given.count == parameters.count ? [] : given))
            }
            return (components: components, requirements: requirements, protocolName: nil)
        }

        mutating func bind(_ declaration: Source.Swift.Declaration) -> Swift.Result<Binding, Reason> {
            guard let owner = declaration.owner else {
                let stated = declaration.requirements.flatMap { resolved($0, from: nil, besides: declaration.generics) }
                return solve(parameters: declaration.generics, requirements: stated + implied(by: declaration))
            }
            let frame = frame(of: owner)
            let ownerParameters = frame.protocolName == nil ? frame.components.flatMap(\.parameters) : ["Self"]
            let parameters = ownerParameters + declaration.generics
            let isProtocol = frame.protocolName != nil
            let itself = frame.components.map { component in
                let arguments = component.parameters + component.given
                return arguments.isEmpty ? component.name : "\(component.name)<\(arguments.joined(separator: ", "))>"
            }.joined(separator: ".")
            let requirements =
                frame.requirements.flatMap { resolved($0, from: owner, besides: parameters) }
                + declaration.requirements.flatMap { requirement in
                    resolved(
                        .init(
                            subject: Planner.subject(requirement.subject, parameters: parameters, protocol: isProtocol),
                            protocols: requirement.protocols,
                            same: isProtocol ? requirement.same : requirement.same.map { Planner.owned($0, by: itself) },
                            within: requirement.within
                        ),
                        from: owner,
                        besides: parameters
                    )
                }
                + implied(by: declaration)
            var binding: Binding
            switch solve(parameters: parameters, requirements: requirements) {
            case .success(let solved): binding = solved
            case .failure(let reason): return .failure(reason)
            }
            if frame.protocolName != nil {
                binding.owner = binding.types["Self"]
                binding.isProtocol = true
            } else if !ownerParameters.isEmpty {
                let prefix = owner.hasPrefix("Swift.") ? "Swift." : ""
                binding.owner =
                    prefix
                    + frame.components.map { component in
                        let arguments = component.parameters.compactMap { binding.types[$0] } + component.given
                        return arguments.isEmpty ? component.name : "\(component.name)<\(arguments.joined(separator: ", "))>"
                    }.joined(separator: ".")
            }
            return .success(binding)
        }

        func implied(by declaration: Source.Swift.Declaration) -> [Source.Swift.Requirement] {
            guard !declaration.generics.isEmpty else { return [] }
            let written = declaration.parameters.map(\.type) + [declaration.result].compactMap { $0 }
            let scope = declaration.owner.map { Planner.key(of: $0).split(separator: ".").map(Swift.String.init) } ?? []
            var found: [Source.Swift.Requirement] = []
            for (base, arguments) in written.flatMap(Planner.applications) {
                let name = Source.Swift.unqualified(base)
                let paths = (Planner.prefixes(of: scope) + [[]]).map { ($0 + [name]).joined(separator: ".") }
                guard let path = paths.lazy.map(types.canonical).first(where: { shapes[$0] != nil }), let shape = shapes[path],
                    shape.parameters.count == arguments.count
                else { continue }
                var given: [Swift.String: Swift.String] = [:]
                for (parameter, argument) in zip(shape.parameters, arguments) where declaration.generics.contains(argument.trimmed) {
                    given[parameter] = argument.trimmed
                }
                for requirement in shape.requirements where requirement.same == nil {
                    let subject = Source.Swift.normalized(requirement.subject)
                    let first = Swift.String(subject.prefix { $0 != "." })
                    guard let generic = given[first] else { continue }
                    found += resolved(
                        .init(subject: generic + subject.dropFirst(first.count), protocols: requirement.protocols, within: requirement.within),
                        from: path,
                        besides: declaration.generics
                    )
                }
            }
            return found
        }

        static func applications(in type: Swift.String) -> [(Swift.String, [Swift.String])] {
            var found: [(Swift.String, [Swift.String])] = []
            var path = ""
            var rest = masked(type)
            while let (shown, written) = rest.popFirst() {
                if written == "<", let first = path.first, first != "." {
                    found.append((path, split(inside(rest.map(\.written)), on: ",")))
                }
                if shown.isLetter || shown.isNumber || "_.`:".contains(shown) { path.append(written) } else { path = "" }
            }
            return found
        }

        static func inside(_ rest: [Swift.Character]) -> Swift.String {
            var level = Level()
            var inside = ""
            for character in rest {
                if character == "<" { level.enter() }
                if character == ">", inside.last != "-" {
                    if level == Level() { break }
                    level.leave()
                }
                inside.append(character)
            }
            return inside
        }

        static func masked(_ type: Swift.String) -> Swift.ArraySlice<(shown: Swift.Character, written: Swift.Character)> {
            Swift.ArraySlice(zip(Source.Swift.masked(type), type).map { ($0, $1) })
        }

        static func prefixes(of components: [Swift.String]) -> [[Swift.String]] {
            var found: [[Swift.String]] = []
            var rest = components
            while !rest.isEmpty {
                found.append(rest)
                rest.removeLast()
            }
            return found
        }

        static func owned(_ type: Swift.String, by owner: Swift.String) -> Swift.String {
            substitute(type, bases: true) { path in
                guard path == "Self" || path.hasPrefix("Self.") else { return nil }
                return owner + path.dropFirst(4)
            }
        }

        static func subject(_ subject: Swift.String, parameters: [Swift.String], protocol isProtocol: Swift.Bool) -> Swift.String {
            let normalized = Source.Swift.normalized(subject)
            if isProtocol {
                if normalized == "Self" || normalized.hasPrefix("Self.") { return normalized }
                let first = Swift.String(normalized.prefix { $0 != "." })
                return parameters.contains(first) ? normalized : "Self.\(normalized)"
            }
            return normalized.hasPrefix("Self.") ? Swift.String(normalized.dropFirst(5)) : normalized
        }

        mutating func solve(parameters: [Swift.String], requirements: [Source.Swift.Requirement]) -> Swift.Result<Binding, Reason> {
            var binding = Binding()
            var pending = parameters
            let bySubject = Dictionary(grouping: requirements) { Source.Swift.normalized($0.subject) }
            for _ in 0...parameters.count {
                var waiting: [Swift.String] = []
                for parameter in pending {
                    let own = bySubject[parameter] ?? []
                    let sames = own.compactMap(\.same)
                    if let same = sames.first(where: { $0 != Source.Swift.Requirement.unstated }) ?? sames.first {
                        var unbound = false
                        _ = Planner.substitute(same) { path in
                            let first = Swift.String(path.prefix { $0 != "." })
                            if parameters.contains(first), binding.types[first] == nil, first != parameter { unbound = true }
                            return nil
                        }
                        if unbound {
                            waiting.append(parameter)
                            continue
                        }
                        let concrete = Planner.substitute(same, binding.named)
                        binding.types[parameter] = concrete
                        binding.associated[parameter] = Planner.candidate(spelled: concrete)?.associated ?? [:]
                        continue
                    }
                    let protocols = Swift.Set(own.flatMap(\.protocols))
                    var associated: [Swift.String: (protocols: Swift.Set<Swift.String>, same: Swift.String?)] = [:]
                    var unbound = false
                    for requirement in requirements {
                        let subject = Source.Swift.normalized(requirement.subject)
                        guard subject.hasPrefix("\(parameter).") else { continue }
                        let name = Swift.String(subject.dropFirst(parameter.count + 1))
                        if name.contains("."), requirement.same == parameter { continue }
                        var entry = associated[name] ?? ([], nil)
                        entry.protocols.formUnion(requirement.protocols)
                        if let same = requirement.same {
                            let first = Swift.String(same.prefix { $0 != "." })
                            if first != parameter, parameters.contains(first), binding.types[first] == nil,
                                !(bySubject[first] ?? []).contains(where: { $0.same != nil })
                            {
                                unbound = true
                            }
                            entry.same = Planner.substitute(same, binding.named)
                        }
                        associated[name] = entry
                    }
                    if unbound {
                        waiting.append(parameter)
                        continue
                    }
                    guard let (concrete, types) = choose(protocols: protocols, associated: associated, depth: Level()) else {
                        let named = protocols.sorted().joined(separator: " & ")
                        return .failure(Reason(text: named.isEmpty ? "no known type meets the requirements on \(parameter)'s associated types" : "no known type conforms to \(named)"))
                    }
                    binding.types[parameter] = concrete
                    binding.associated[parameter] = types
                }
                if waiting.isEmpty { return .success(binding) }
                pending = waiting
            }
            return .failure(Reason(text: "generic parameters that are the same as each other in a loop"))
        }

        func conforming() -> [Source.Swift.Standard.Candidate] {
            if let found = lookup.conformers { return found }
            let found = types.shared.ordered(conformers).partitioned { $0.needs.isEmpty }
            lookup.conformers = found
            return found
        }

        mutating func choose(
            protocols: Swift.Set<Swift.String>,
            associated: [Swift.String: (protocols: Swift.Set<Swift.String>, same: Swift.String?)],
            depth: Level
        ) -> (Swift.String, [Swift.String: Swift.String])? {
            guard depth.isBelow(3) else { return nil }
            if let empty = empty(protocols: protocols, associated: associated, depth: depth) { return empty }
            candidates: for candidate in Source.Swift.Standard.candidates + conforming()
            where protocols.isSubset(of: candidate.protocols) && candidate.protocols.isDisjoint(with: excluded) {
                var element = "Int"
                if candidate.spelled.hasSuffix("<E>") {
                    let wanted = associated["Element"]
                    let needed = protocols.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(candidate.needs[$1] ?? []) }
                    if let same = wanted?.same {
                        element = Source.Swift.normalized(same)
                        guard needed.isEmpty || conformance(of: element).map({ needed.isSubset(of: $0.protocols) }) == true else { continue }
                    } else if case let every = needed.union(wanted?.protocols ?? []), !every.isEmpty {
                        guard let (chosen, _) = choose(protocols: every, associated: [:], depth: depth.next) else { continue }
                        element = chosen
                    }
                }
                let spelled = Planner.filled(candidate.spelled, with: element)
                if !Source.Swift.Standard.candidates.contains(candidate), value(probing: spelled) == nil { continue }
                let types = candidate.associated.mapValues { Planner.filled($0, with: element) }
                for (name, wanted) in associated {
                    guard let type = types[name] else { continue candidates }
                    if let same = wanted.same, !isSame(same, type) { continue candidates }
                    if !wanted.protocols.isEmpty, !(Planner.candidate(spelled: type).map { wanted.protocols.isSubset(of: $0.protocols) } == true) {
                        continue candidates
                    }
                }
                return (spelled, types)
            }
            return nil
        }

        func isSame(_ type: Swift.String, _ other: Swift.String) -> Swift.Bool {
            if Source.Swift.normalized(type) == Source.Swift.normalized(other) { return true }
            return Source.Swift.normalized(expanded(type) ?? type) == Source.Swift.normalized(expanded(other) ?? other)
        }

        mutating func empty(
            protocols: Swift.Set<Swift.String>,
            associated: [Swift.String: (protocols: Swift.Set<Swift.String>, same: Swift.String?)],
            depth: Level
        ) -> (Swift.String, [Swift.String: Swift.String])? {
            let sequence = Source.Swift.Standard.sequence
            guard protocols.contains("AsyncSequence"), protocols.isSubset(of: sequence.protocols),
                sequence.protocols.isDisjoint(with: excluded),
                associated.keys.allSatisfy({ $0 == "Element" || $0 == "Failure" || $0.hasPrefix("Element.") })
            else { return nil }
            let within = associated.reduce(into: [Swift.String: (protocols: Swift.Set<Swift.String>, same: Swift.String?)]()) { found, entry in
                guard entry.key.hasPrefix("Element.") else { return }
                found[Swift.String(entry.key.dropFirst("Element.".count))] = entry.value
            }
            var types = ["Element": "Int", "Failure": "Never"]
            for (name, usual) in types {
                let wanted = associated[name] ?? ([], nil)
                let inner = name == "Element" ? within : [:]
                if let same = wanted.same {
                    types[name] = Source.Swift.normalized(same)
                } else if !inner.isEmpty || !wanted.protocols.isEmpty && conformance(of: usual).map({ wanted.protocols.isSubset(of: $0.protocols) }) != true {
                    guard let (chosen, _) = choose(protocols: wanted.protocols, associated: inner, depth: depth.next) else { return nil }
                    types[name] = chosen
                }
            }
            return ("\(sequence.spelled)<\(types.sorted { $0.key < $1.key }.map(\.value).joined(separator: ", "))>", types)
        }

        func conformance(of type: Swift.String) -> Source.Swift.Standard.Candidate? {
            let normalized = Source.Swift.normalized(type)
            let spelled = lookup.candidates ?? conforming().reduce(into: [:]) { $0[$1.spelled] = $1 }
            lookup.candidates = spelled
            if let standard = Planner.candidate(spelled: type) {
                guard let extended = spelled[normalized] else { return standard }
                return .init(
                    spelled: normalized,
                    protocols: standard.protocols.union(extended.protocols),
                    associated: standard.associated.merging(extended.associated) { first, _ in first },
                    needs: standard.needs
                )
            }
            if let exact = spelled[normalized] { return exact }
            guard let (base, arguments) = Planner.generic(normalized), arguments.count == 1,
                let generic = spelled["\(base)<E>"]
            else { return nil }
            let element = arguments[0]
            let given = conformance(of: element)?.protocols ?? []
            return .init(
                spelled: normalized,
                protocols: generic.protocols.filter { given.isSuperset(of: generic.needs[$0] ?? []) },
                associated: generic.associated.mapValues { Planner.filled($0, with: element) }
            )
        }

        static func filled(_ type: Swift.String, with element: Swift.String) -> Swift.String {
            type == "E" ? element : type.replacing("<E>", with: "<\(element)>")
        }

        static func candidate(spelled type: Swift.String) -> Source.Swift.Standard.Candidate? {
            let normalized = Source.Swift.normalized(type)
            if let found = Source.Swift.Standard.candidates.first(where: { $0.spelled == normalized }) { return found }
            if let (base, arguments) = Planner.generic(normalized), base == Source.Swift.Standard.empty, arguments.count == 2 {
                return .init(
                    spelled: normalized,
                    protocols: Source.Swift.Standard.sequence.protocols,
                    associated: ["Element": arguments[0], "Failure": arguments[1]]
                )
            }
            guard let (base, arguments) = Planner.generic(normalized), arguments.count == 1,
                let generic = Source.Swift.Standard.candidates.first(where: { $0.spelled == "\(base)<E>" })
            else { return nil }
            let element = arguments[0]
            return .init(
                spelled: "\(base)<\(element)>",
                protocols: generic.protocols,
                associated: generic.associated.mapValues { Planner.filled($0, with: element) }
            )
        }

        func resolve(protocol name: Swift.String, from scope: Swift.String?, through followed: Swift.Set<Swift.String> = []) -> Swift.String? {
            let plain = Source.Swift.plain(name)
            let selected = name.contains("::")
            var path = selected ? [] : scope.map { Planner.key(of: Source.Swift.plain($0)).split(separator: ".").map(Swift.String.init) } ?? []
            while true {
                let full = (path + [plain]).joined(separator: ".")
                if types.protocols[full] != nil { return full }
                if let alias = types.aliases[full], !followed.contains(full), Source.Swift.plain(alias.type) != full {
                    return resolve(protocol: alias.type, from: alias.scope, through: followed.union([full]))
                }
                if path.isEmpty { return nil }
                path.removeLast()
            }
        }

        func placed(_ requirement: Source.Swift.Requirement, besides generics: [Swift.String] = []) -> Source.Swift.Requirement {
            .init(
                subject: requirement.subject,
                protocols: requirement.protocols,
                same: requirement.same.map { placed($0, within: requirement.within, besides: generics) },
                within: requirement.within
            )
        }

        func placed(_ type: Swift.String, within levels: [Swift.String], besides generics: [Swift.String] = []) -> Swift.String {
            let scopes = levels.reversed().map { types.canonical(Planner.key(of: $0)) }.filter { types.protocols[Source.Swift.plain($0)] == nil }
            guard !scopes.isEmpty else { return type }
            let parameters = Swift.Set(generics + scopes.flatMap { frame(of: $0).components.flatMap(\.parameters) })
            return Planner.substitute(type, bases: true) { path in
                guard !path.hasPrefix("."), !path.contains("::"), let first = path.split(separator: ".").first.map(Swift.String.init),
                    first != "Swift", first != "Self", !parameters.contains(first)
                else { return nil }
                return scopes.first { types.names("\($0).\(first)") }.map { "\(itself($0)).\(path)" }
            }
        }

        func itself(_ scope: Swift.String) -> Swift.String {
            frame(of: scope).components.map { component in
                component.parameters.isEmpty ? component.name : "\(component.name)<\(component.parameters.joined(separator: ", "))>"
            }.joined(separator: ".")
        }

        func resolved(
            _ written: Source.Swift.Requirement,
            from scope: Swift.String?,
            besides generics: [Swift.String] = []
        ) -> [Source.Swift.Requirement] {
            let requirement = placed(written, besides: generics)
            var associated: [Source.Swift.Requirement] = []
            let protocols = requirement.protocols.map { written in
                let (name, arguments) = Planner.stripped(written)
                guard !arguments.isEmpty else { return resolve(protocol: written, from: scope) ?? written }
                let found = resolve(protocol: name, from: scope) ?? Source.Swift.plain(name)
                guard let primaries = types.primaries[found] ?? Source.Swift.Standard.primaries[found], primaries.count == arguments.count
                else { return written }
                for (primary, argument) in zip(primaries, arguments) {
                    let same = placed(argument.trimmed, within: requirement.within, besides: generics)
                    associated.append(.init(subject: "\(requirement.subject).\(primary)", same: same))
                }
                return found
            }
            return [.init(subject: requirement.subject, protocols: protocols, same: requirement.same.map(selecting))] + associated.map(selecting)
        }

        func lineage(_ name: Swift.String) -> Swift.Set<Swift.String> {
            var found: Swift.Set<Swift.String> = [name]
            var pending = [name]
            while let next = pending.popLast() {
                for inherited in types.protocols[next] ?? [] {
                    let full = resolve(protocol: inherited, from: next) ?? Source.Swift.normalized(inherited)
                    if found.insert(full).inserted { pending.append(full) }
                }
            }
            return found
        }

        var conformers: [Source.Swift.Standard.Candidate] {
            var gathered: [Swift.String: Gathered] = [:]
            var order: [Swift.String] = []
            for conformance in types.conformances {
                let base = types.canonical(Planner.key(of: conformance.type))
                let parameters = shapes[base]?.parameters ?? Source.Swift.Standard.generics[base]?.parameters ?? []
                let required = (shapes[base]?.requirements ?? Source.Swift.Standard.generics[base]?.requirements ?? []).map { placed($0) } + conformance.requirements.map { placed($0) }
                var arguments: [Swift.String] = []
                let bySubject = Dictionary(grouping: required) { Source.Swift.normalized($0.subject) }
                let open =
                    parameters == ["Element"] && Source.Swift.Standard.generics[base] != nil
                    && !(bySubject["Element"] ?? []).contains { $0.same != nil }
                for parameter in parameters {
                    if open {
                        arguments.append("E")
                        continue
                    }
                    let own = bySubject[parameter] ?? []
                    if let same = own.compactMap(\.same).first {
                        arguments.append(Source.Swift.normalized(same))
                        continue
                    }
                    guard let chosen = argument(for: parameter, meeting: required, given: zip(parameters, arguments)) else { break }
                    arguments.append(chosen)
                }
                guard arguments.count == parameters.count else { continue }
                let spelled = arguments.isEmpty ? conformance.type : "\(base)<\(arguments.joined(separator: ", "))>"
                var conformed: Swift.Set<Swift.String> = ["Copyable", "Escapable"]
                for name in conformance.protocols {
                    if let own = resolve(protocol: name, from: conformance.scope) {
                        conformed.formUnion(lineage(own))
                    } else {
                        conformed.insert(Source.Swift.normalized(name))
                    }
                }
                let given = Planner.candidate(spelled: spelled)?.protocols ?? []
                let needed =
                    open
                    ? Swift.Set((bySubject["Element"] ?? []).flatMap(\.protocols).compactMap { resolve(protocol: $0, from: conformance.scope) })
                    : []
                if gathered[spelled] == nil { order.append(spelled) }
                var found = gathered[spelled, default: Gathered()]
                for name in conformed.subtracting(given).subtracting(["Copyable", "Escapable"]) {
                    found.needs[name] = found.needs[name].map { $0.isEmpty || needed.isEmpty ? [] : $0 } ?? needed
                }
                conformed.formUnion(given)
                if base == "ArraySlice" || base == "ContiguousArray", let array = Planner.candidate(spelled: "Array<Int>") {
                    conformed.formUnion(array.protocols)
                }
                if base == "Optional", let wrapped = arguments.first, let standard = Planner.candidate(spelled: wrapped) {
                    conformed.formUnion(standard.protocols.intersection(Source.Swift.Standard.common))
                }
                found.associated.merge(zip(parameters, arguments)) { first, _ in first }
                found.associated.merge(aliased(in: base, parameters: parameters, arguments: arguments)) { first, _ in first }
                found.protocols.formUnion(conformed)
                gathered[spelled] = found
            }
            return order.compactMap { spelled in
                guard let found = gathered[spelled], found.protocols.contains(where: { types.protocols[$0] != nil }) else { return nil }
                return .init(spelled: spelled, protocols: found.protocols, associated: found.associated, needs: found.needs.filter { !$0.value.isEmpty })
            }.partitioned { $0.needs.isEmpty }
        }

        func argument(
            for parameter: Swift.String,
            meeting requirements: [Source.Swift.Requirement],
            given: some Swift.Sequence<(Swift.String, Swift.String)>
        ) -> Swift.String? {
            let given = given.reduce(into: [:]) { $0[$1.0] = $1.1 }
            var protocols: Swift.Set<Swift.String> = []
            var members: [Swift.String: Swift.String] = [:]
            for requirement in requirements {
                let subject = Source.Swift.normalized(requirement.subject)
                if subject == parameter { protocols.formUnion(requirement.protocols.map(Source.Swift.normalized)) }
                guard subject.hasPrefix("\(parameter)."), let same = requirement.same else { continue }
                members[Swift.String(subject.dropFirst(parameter.count + 1))] = Planner.substitute(Source.Swift.normalized(same)) { given[$0] }
            }
            if protocols.contains("AsyncSequence"), protocols.isSubset(of: Source.Swift.Standard.sequence.protocols) {
                return "\(Source.Swift.Standard.empty)<\(members["Element"] ?? "Int"), \(members["Failure"] ?? "Never")>"
            }
            for candidate in Source.Swift.Standard.candidates where protocols.isSubset(of: candidate.protocols) {
                let element = members["Element"]
                guard element != nil || !candidate.spelled.contains("<") else { continue }
                let filled = { (type: Swift.String) in
                    element.map { Planner.filled(type, with: $0) } ?? type
                }
                guard members.allSatisfy({ name, same in candidate.associated[name].map(filled) == same }) else { continue }
                return filled(candidate.spelled)
            }
            return nil
        }

        var aliasMembers: [Swift.String: [(member: Swift.String, type: Swift.String, levels: [Swift.String])]] {
            if let found = lookup.members { return found }
            var found: [Swift.String: [(member: Swift.String, type: Swift.String, levels: [Swift.String])]] = [:]
            for (name, alias) in types.aliases {
                guard let dot = name.lastIndex(of: ".") else { continue }
                let member = Swift.String(name[dot...].dropFirst())
                found[Swift.String(name[..<dot]), default: []].append((member, alias.type, [name].compactMap { types.levels[$0] }.flatMap(\.self)))
            }
            lookup.members = found
            return found
        }

        func aliased(in base: Swift.String, parameters: [Swift.String], arguments: [Swift.String]) -> [Swift.String: Swift.String] {
            var found: [Swift.String: Swift.String] = [:]
            for alias in aliasMembers[Source.Swift.plain(base)] ?? [] {
                let target = placed(alias.type, within: alias.levels, besides: parameters)
                found[alias.member] = Planner.substitute(Source.Swift.normalized(target)) { path in
                    zip(parameters, arguments).first { $0.0 == path }?.1
                }
            }
            return found
        }

        func scopes(of declaration: Source.Swift.Declaration) -> Swift.Set<Swift.String>? {
            guard !declaration.levels.isEmpty, declaration.owner.map({ frame(of: $0).protocolName == nil }) == true else { return nil }
            return Swift.Set(declaration.levels.map { Source.Swift.plain(types.canonical(Planner.key(of: $0))) })
        }

        func reachable(_ type: Swift.String, declaration: Source.Swift.Declaration, binding: Binding) -> Swift.String {
            guard !binding.isProtocol, let owner = binding.owner ?? declaration.owner else { return type }
            let components = Planner.components(of: owner)
            let scopes = scopes(of: declaration)
            return Planner.substitute(type, bases: true) { path in
                guard !path.contains("::"), let first = path.split(separator: ".", omittingEmptySubsequences: false).first,
                    !first.isEmpty, binding.types[Swift.String(first)] == nil
                else { return nil }
                for scope in Planner.prefixes(of: components).map({ $0.joined(separator: ".") }) {
                    guard scopes?.contains(Source.Swift.plain(types.canonical(Planner.key(of: scope)))) != false else { continue }
                    if types.names("\(Planner.key(of: scope)).\(first)") { return "\(scope).\(path)" }
                }
                return nil
            }
        }

        static func rewrite(_ type: Swift.String, declaration: Source.Swift.Declaration, binding: Binding) -> Swift.String {
            let owner = declaration.owner.map(Source.Swift.unqualified)
            return substitute(type) { path in
                if path.hasSuffix(".Type"), path.count > 5 {
                    let base = Swift.String(path.dropLast(5))
                    return "\(rewrite(base, declaration: declaration, binding: binding)).Type"
                }
                let normalized = Source.Swift.unqualified(path)
                if let owner, let concrete = binding.owner {
                    if normalized == owner { return concrete }
                    if normalized.hasPrefix("\(owner).") {
                        let rest = Swift.String(normalized.dropFirst(owner.count + 1))
                        if binding.isProtocol { return binding.associated["Self"]?[rest] }
                        return "\(concrete).\(rest)"
                    }
                }
                let parts = normalized.split(separator: ".").map(Swift.String.init)
                guard let first = parts.first else { return nil }
                if let type = binding.types[first] {
                    if parts.count == 1 { return type }
                    if parts.count == 2 { return binding.associated[first]?[parts[1]] ?? "\(type).\(parts[1])" }
                    return nil
                }
                if binding.isProtocol, parts.count == 1 { return binding.associated["Self"]?[first] }
                return nil
            }
        }
    }

    extension Planner {
        static func selected(_ type: Swift.String) -> Swift.Bool { type.prefix { $0 != "<" }.contains("::") }

        func exact(_ spelled: Swift.String) -> Swift.String? {
            let key = types.canonical(spelled)
            return owners.contains(key) || known.contains(key) ? key : nil
        }

        func own(_ spelled: Swift.String) -> Swift.String? {
            let key = types.canonical(spelled)
            if owners.contains(key) { return key }
            let ofOwners = lookup.owners ?? Lookup.endings(of: owners)
            lookup.owners = ofOwners
            if let ending = ofOwners[key] { return ending }
            if known.contains(key) { return key }
            let ofKnown = lookup.known ?? Lookup.endings(of: known)
            lookup.known = ofKnown
            if let ending = ofKnown[key] { return ending }
            return nil
        }

        mutating func value(of type: Swift.String, depth: Level) -> Swift.String? {
            let written = type.trimmed
            let normalized = Source.Swift.normalized(written)
            if let name = made[normalized] { return name }
            if let stated = stated(normalized) {
                return made(normalized, type: stated.type, expression: stated.expression, uses: [])
            }
            guard depth.isBelow(8) else { return nil }
            if normalized.hasPrefix("any "), !normalized.contains("->") {
                return existential(written: written, depth: depth)
            }
            if isProtocol(written) { return value(of: "any \(written)", depth: depth) }
            if normalized.hasSuffix("?") {
                guard let wrapped = value(of: Swift.String(written.dropLast()), depth: depth) else { return nil }
                let type = typeOf(wrapped)
                let optional = type.hasPrefix("any ") ? "(\(type))?" : "\(type)?"
                return made(normalized, type: optional, expression: "Self.\(wrapped)", uses: [wrapped])
            }
            if normalized.hasSuffix(".Type") {
                return made(normalized, type: written, expression: "\(written.dropLast(5)).self", uses: [])
            }
            if let literal = Source.Swift.Standard.literals[normalized] {
                return made(normalized, type: written, expression: literal, uses: [])
            }
            if !types.shadowing.contains(where: { written.contains("\($0.value)::\($0.key)") }), let atom = vocabulary.atom(written) {
                return made(normalized, type: written, expression: atom, uses: [])
            }
            if let (base, arguments) = Planner.generic(normalized), !declared.contains(base) {
                if base == "AsyncStream", arguments.count == 1 {
                    return made(normalized, type: written, expression: "\(Source.Swift.qualified(written)) { $0.finish() }", uses: [])
                }
                if base == Source.Swift.Standard.empty {
                    return made(normalized, type: written, expression: "\(Source.Swift.qualified(written))()", uses: [])
                }
            }
            if normalized.hasPrefix("("), normalized.hasSuffix(")"), !normalized.contains("->") {
                let parts = Planner.split(Swift.String(written.dropFirst().dropLast()), on: ",")
                if parts.count == 1 { return value(of: parts[0], depth: depth) }
                var names: [Swift.String] = []
                var elements: [Swift.String] = []
                var types: [Swift.String] = []
                for part in parts {
                    let labelled = Planner.split(part, on: ":")
                    let (label, type) = labelled.count == 2 ? ("\(labelled[0]): ", labelled[1]) : ("", part)
                    guard let name = value(of: type, depth: depth.next) else { return nil }
                    names.append(name)
                    elements.append("\(label)Self.\(name)")
                    types.append("\(label)\(typeOf(name))")
                }
                return made(normalized, type: "(\(types.joined(separator: ", ")))", expression: "(\(elements.joined(separator: ", ")))", uses: names)
            }
            if normalized.hasPrefix("["), normalized.hasSuffix("]") {
                let inside = Swift.String(written.dropFirst().dropLast())
                let parts = Planner.split(inside, on: ":")
                if parts.count == 1 {
                    guard let element = value(of: parts[0], depth: depth.next) else { return emptied(written, of: parts, as: "[]") }
                    return made(normalized, type: "[\(typeOf(element))]", expression: "[Self.\(element)]", uses: [element])
                }
                guard parts.count == 2 else { return nil }
                guard let key = value(of: parts[0], depth: depth.next), let item = value(of: parts[1], depth: depth.next) else {
                    return emptied(written, of: parts, as: "[:]")
                }
                return made(normalized, type: "[\(typeOf(key)): \(typeOf(item))]", expression: "[Self.\(key): Self.\(item)]", uses: [key, item])
            }
            if let (base, _) = Planner.generic(normalized), Source.Swift.Standard.generics[base] != nil, let (_, arguments) = Planner.generic(written) {
                return standard(base: base, arguments: arguments, written: written, depth: depth)
            }
            if let target = expanded(written) {
                return aliased(written, to: target, depth: depth)
            }
            return known(conforming: written) ?? own(written: written, depth: depth) ?? known(value: written)
        }

        mutating func emptied(_ written: Swift.String, of elements: [Swift.String], as expression: Swift.String) -> Swift.String? {
            guard elements.contains(where: isBuilding) else { return nil }
            let key = "empty \(Source.Swift.normalized(written))"
            return made[key] ?? made(key, type: written, expression: expression, uses: [])
        }

        func isBuilding(_ type: Swift.String) -> Swift.Bool {
            let normalized = Source.Swift.normalized(type.trimmed)
            if building.contains(normalized) || boxing.contains(normalized) || boxing.contains("any \(normalized)") { return true }
            if normalized.hasSuffix("?") { return isBuilding(Swift.String(normalized.dropLast())) }
            if normalized.hasPrefix("["), normalized.hasSuffix("]") {
                return Planner.split(Swift.String(normalized.dropFirst().dropLast()), on: ":").contains(where: isBuilding)
            }
            guard let (base, arguments) = Planner.generic(normalized), Source.Swift.Standard.generics[base] != nil else { return false }
            return arguments.contains(where: isBuilding)
        }

        mutating func aliased(_ written: Swift.String, to target: Swift.String, depth: Level) -> Swift.String? {
            let normalized = Source.Swift.normalized(written)
            if let atom = vocabulary.atom(target) {
                return made(normalized, type: written, expression: atom, uses: [])
            }
            guard let name = value(of: target, depth: depth.next) else { return nil }
            return made(normalized, type: written, expression: "Self.\(name)", uses: [name])
        }

        func expanded(_ type: Swift.String) -> Swift.String? {
            let components = Planner.components(of: Source.Swift.normalized(type.trimmed))
            let whole = components.map { Planner.stripped($0).0 }.joined(separator: ".")
            guard !declared.contains(Source.Swift.plain(whole)) else { return nil }
            for prefix in Planner.prefixes(of: components) {
                let given = prefix.suffix(1).flatMap { Planner.stripped($0).1 }
                let path = prefix.map { Planner.stripped($0).0 }.joined(separator: ".")
                let key = Source.Swift.plain(path)
                guard !declared.contains(key), let alias = types.aliases[key] else { continue }
                let parameters = types.generic[key] ?? []
                guard given.count == parameters.count else { continue }
                let named = zip(parameters, given).reduce(into: [:]) { $0[$1.0] = $1.1 }
                let written = named.isEmpty ? alias.type : Planner.substitute(Source.Swift.normalized(alias.type), bases: true) { named[$0] }
                let target =
                    enclosed(written, under: prefix.dropLast())
                    ?? Planner.qualified(Source.Swift.normalized(written), from: alias.scope, among: types.aliases, declared: declared, shared: shared)
                guard Planner.key(of: target) != key else { return nil }
                return ([target] + components.dropFirst(prefix.count)).joined(separator: ".")
            }
            return nil
        }

        func enclosed(_ target: Swift.String, under enclosing: [Swift.String]) -> Swift.String? {
            let written = enclosing.joined(separator: ".")
            let first = target.prefix(Source.Swift.masked(target).prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "`" }.count)
            guard written.contains("<") else { return nil }
            var given: [Swift.String: Swift.String] = [:]
            var path = ""
            for component in enclosing {
                let (name, arguments) = Planner.stripped(component)
                path = path.isEmpty ? name : "\(path).\(name)"
                let parameters = shapes[path]?.parameters ?? []
                if parameters.count == arguments.count { given.merge(zip(parameters, arguments)) { _, inner in inner } }
            }
            let normalized = Source.Swift.normalized(target)
            let bound = Planner.substitute(normalized, bases: true) { given[$0] }
            if declared.contains(Source.Swift.plain("\(Planner.key(of: written)).\(first)")) { return "\(written).\(bound)" }
            return bound == normalized ? nil : bound
        }

        func selecting(_ requirement: Source.Swift.Requirement) -> Source.Swift.Requirement {
            .init(subject: requirement.subject, protocols: requirement.protocols, same: requirement.same.map(selecting))
        }

        func selecting(_ type: Swift.String) -> Swift.String {
            let shadowing = types.shadowing
            guard !shadowing.isEmpty else { return type }
            return Planner.substitute(type, bases: true) { path in
                if let module = shadowing[path] { return "\(module)::\(path)" }
                let components = path.split(separator: ".", maxSplits: 2)
                guard !path.contains("::"), let (root, member) = Swift.Array(zip(components, components.dropFirst())).first, let module = shadowing[Swift.String(root)],
                    types.names("\(root).\(member)")
                else { return nil }
                return "\(module)::\(path)"
            }
        }

        func isNonescapable(_ result: Swift.String) -> Swift.Bool {
            let base = Planner.key(of: Source.Swift.unqualified(result))
            let spans: Swift.Set<Swift.String> = ["Span", "RawSpan", "MutableSpan", "MutableRawSpan", "OutputSpan", "OutputRawSpan", "UTF8Span"]
            return spans.contains(base) || shapes[base]?.isNonescapable == true
        }

        func rewriting(_ declaration: Source.Swift.Declaration, binding: Binding) -> (Swift.String) -> Swift.String {
            let (aliases, declared, shared, sealed) = (types.aliases, declared, shared, binding.sealed)
            let scopes = scopes(of: declaration)
            return { type in
                let rewritten = Planner.rewrite(type, declaration: declaration, binding: sealed)
                return selecting(
                    binding.unsealed(
                        Planner.qualified(
                            enclosed(scoped(rewritten, from: declaration.owner), binding: sealed, within: scopes),
                            from: declaration.owner,
                            among: aliases,
                            declared: declared,
                            shared: shared,
                            within: scopes.map { scopes in { scopes.contains(Source.Swift.plain(types.canonical($0))) } }
                        )
                    )
                )
            }
        }

        func enclosed(_ type: Swift.String, binding: Binding, within scopes: Swift.Set<Swift.String>?) -> Swift.String {
            guard let owner = binding.owner, owner.contains("<") else { return type }
            let components = Planner.components(of: owner)
            return Planner.substitute(type, bases: true) { path in
                guard !path.hasPrefix("."), !path.contains("::"), let first = path.split(separator: ".").first else { return nil }
                for scope in Planner.prefixes(of: components).dropFirst().map({ $0.joined(separator: ".") }) {
                    guard scopes?.contains(Source.Swift.plain(types.canonical(Planner.key(of: scope)))) != false,
                        declared.contains(Source.Swift.plain("\(Planner.key(of: scope)).\(first)"))
                    else { continue }
                    return scope.contains("<") ? "\(scope).\(path)" : nil
                }
                return nil
            }
        }

        func scoped(_ type: Swift.String, from scope: Swift.String?) -> Swift.String {
            guard Planner.isExistential(type) else { return type }
            return Planner.substitute(type, bases: true) { resolve(protocol: $0, from: scope) }
        }

        func opened(_ declaration: Source.Swift.Declaration) -> Source.Swift.Declaration {
            var generics = declaration.generics
            var requirements = declaration.requirements
            let parameters = declaration.parameters.map { parameter in
                let isOptional = parameter.type.hasPrefix("(some ") && parameter.type.hasSuffix(")?")
                guard !parameter.defaulted, isOptional || parameter.type.hasPrefix("some ") else { return parameter }
                let name = "Opaque\(generics.count + 1)"
                generics.append(name)
                let composition = isOptional ? parameter.type.dropFirst(6).dropLast(2) : parameter.type.dropFirst(5)
                requirements.append(.init(subject: name, protocols: Planner.constraints(composition)))
                return .init(label: parameter.label, type: isOptional ? "\(name)?" : name, defaulted: false, isInout: parameter.isInout)
            }
            var opened = Source.Swift.Declaration(
                kind: declaration.kind,
                owner: declaration.owner,
                name: declaration.name,
                parameters: parameters,
                result: declaration.result,
                isOfClass: declaration.isOfClass,
                stored: declaration.stored,
                throwing: declaration.throwing,
                failable: declaration.failable,
                generics: generics,
                requirements: requirements,
                isMutating: declaration.isMutating,
                isAsync: declaration.isAsync
            )
            opened.levels = declaration.levels
            return opened
        }

        static func constraints(_ composition: Swift.Substring) -> [Swift.String] {
            split(Swift.String(composition), on: "&")
                .map(Source.Swift.normalized)
                .filter { !$0.hasPrefix("~") }
        }

        static func isOpaque(_ type: Swift.String) -> Swift.Bool { uses("some", in: type) }

        static func isExistential(_ type: Swift.String) -> Swift.Bool { uses("any", in: type) }

        static func uses(_ keyword: Swift.String, in type: Swift.String) -> Swift.Bool {
            type.split { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == "`" || $0 == " ") }
                .contains { $0.drop { $0 == " " }.hasPrefix("\(keyword) ") }
        }

        func isProtocol(_ type: Swift.String) -> Swift.Bool {
            let parts = Planner.split(type, on: "&")
            return !parts.isEmpty
                && parts.allSatisfy { part in
                    let name = Planner.stripped(part).0
                    guard Source.Swift.masked(name).allSatisfy({ $0.isLetter || $0.isNumber || "_.`:".contains($0) }) else { return false }
                    if resolve(protocol: name, from: nil) != nil { return true }
                    let normalized = Source.Swift.normalized(name)
                    return Source.Swift.Standard.protocols.contains(normalized) && !types.names(normalized) && own(normalized) == nil
                }
        }

        mutating func existential(written: Swift.String, depth: Level) -> Swift.String? {
            let normalized = Source.Swift.normalized(written)
            guard !normalized.hasSuffix(".Type"), !boxing.contains(normalized) else { return nil }
            boxing.insert(normalized)
            defer { boxing.remove(normalized) }
            let requirements = resolved(.init(subject: "Value", protocols: Planner.constraints(written.dropFirst(4))), from: nil)
            var associated: [Swift.String: (protocols: Swift.Set<Swift.String>, same: Swift.String?)] = [:]
            for requirement in requirements.dropFirst() {
                associated[Swift.String(requirement.subject.dropFirst("Value.".count))] = ([], requirement.same)
            }
            let protocols = Swift.Set(requirements.prefix(1).flatMap(\.protocols))
            guard let (concrete, _) = choose(protocols: protocols, associated: associated, depth: Level()),
                let name = value(of: concrete, depth: depth.next)
            else { return nil }
            return made(normalized, type: written, expression: "Self.\(name)", uses: [name])
        }

        static func qualified(
            _ type: Swift.String,
            from scope: Swift.String?,
            among aliases: [Swift.String: (type: Swift.String, scope: Swift.String?)],
            declared: Swift.Set<Swift.String>,
            shared: Swift.Set<Swift.String>,
            within isLevel: ((Swift.String) -> Swift.Bool)? = nil
        ) -> Swift.String {
            guard let scope else { return type }
            var enclosing = Planner.components(of: scope).map { Planner.stripped($0).0 }
            var candidates: [(plain: Swift.String, written: Swift.String)] = []
            while !enclosing.isEmpty {
                let written = enclosing.joined(separator: ".")
                let plain = Source.Swift.unqualified(written)
                if isLevel?(plain) != false { candidates.append((plain, written)) }
                enclosing.removeLast()
            }
            return substitute(type, bases: true) { path in
                guard !path.contains("::"), let first = path.split(separator: ".").first.map(Swift.String.init), first != "Swift" else { return nil }
                for candidate in candidates {
                    if aliases[Source.Swift.plain("\(candidate.plain).\(first)")] != nil { return "\(candidate.plain).\(path)" }
                    if declared.contains(Source.Swift.plain("\(candidate.plain).\(path)")), Planner.ambiguous(path, among: declared, shared: shared) {
                        return "\(candidate.written).\(path)"
                    }
                }
                return nil
            }
        }

        static func ambiguous(_ name: Swift.String, among declared: Swift.Set<Swift.String>, shared: Swift.Set<Swift.String>) -> Swift.Bool {
            let plain = Source.Swift.plain(name)
            return declared.contains(plain) || shared.contains(plain)
        }

        static func shared(among declared: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            var once: Swift.Set<Swift.String> = []
            var shared: Swift.Set<Swift.String> = []
            for name in declared {
                for ending in Swift.Set(name.suffixes(after: ".").map(Swift.String.init)) where !once.insert(ending).inserted { shared.insert(ending) }
            }
            return shared
        }

        var shared: Swift.Set<Swift.String> {
            if let found = lookup.shared { return found }
            let found = Planner.shared(among: declared)
            lookup.shared = found
            return found
        }

        mutating func standard(base: Swift.String, arguments: [Swift.String], written: Swift.String, depth: Level) -> Swift.String? {
            let normalized = Source.Swift.normalized(written)
            var names: [Swift.String] = []
            for argument in arguments.prefix(base == "Result" ? 1 : arguments.count) {
                guard let name = value(of: argument, depth: depth.next) else {
                    switch base {
                    case "Array", "ContiguousArray", "ArraySlice", "Set": return emptied(written, of: arguments, as: "[]")
                    case "Dictionary", "KeyValuePairs": return emptied(written, of: arguments, as: "[:]")
                    default: return nil
                    }
                }
                names.append(name)
            }
            let members = names.map { "Self.\($0)" }
            let list = members.joined(separator: ": ")
            let expression: Swift.String
            switch (base, members.count) {
            case ("Array", 1), ("ContiguousArray", 1), ("ArraySlice", 1), ("Set", 1), ("Dictionary", 2), ("KeyValuePairs", 2): expression = "[\(list)]"
            case ("Optional", 1): expression = list
            case ("Range", 1): expression = "\(list)..<\(list)"
            case ("ClosedRange", 1): expression = "\(list)...\(list)"
            case ("Result", 1): expression = ".success(\(list))"
            default: return nil
            }
            let types = names.map(typeOf) + arguments.dropFirst(names.count)
            return made(normalized, type: "\(written.prefix { $0 != "<" })<\(types.joined(separator: ", "))>", expression: expression, uses: names)
        }

        mutating func own(written type: Swift.String, depth: Level) -> Swift.String? {
            let normalized = Source.Swift.normalized(type)
            guard building.insert(normalized).inserted else { return nil }
            defer { building.remove(normalized) }
            guard let full = Planner.selected(normalized) ? exact(Planner.key(of: normalized)) : own(Planner.key(of: normalized)) else { return nil }
            let raw = sources[full]?.first?.owner ?? full
            let written = Planner.key(of: normalized) == full ? type : raw + type.drop { $0 != "<" }
            let frame = frame(of: full)
            let parameters = frame.components.flatMap(\.parameters)
            let (_, arguments) = Planner.stripped(normalized)
            guard arguments.count == parameters.count else { return nil }
            var binding = Binding(owner: written)
            for (parameter, argument) in zip(parameters, arguments) {
                binding.types[parameter] = argument
                binding.associated[parameter] = conformance(of: argument)?.associated ?? [:]
            }
            let owned = types.shared.ordered([full].compactMap { sources[$0] }.flatMap(\.self)).filter { declaration in
                guard let owner = declaration.owner, types.canonical(Planner.key(of: owner)) == full, !declaration.isAsync,
                    !declaration.failable,
                    !declaration.parameters.contains(where: { ["IntegerLiteralType", "FloatLiteralType"].contains($0.type) })
                else { return false }
                return Planner.fits(owner, parameters: parameters, binding: binding)
                    && holds(declaration.requirements.flatMap { resolved($0, from: full) }, binding: binding)
            }
            let fitting = owned.filter { $0.unpacked || $0.refusal == nil && Planner.isBound($0) }
            let usable = fitting.filter { !$0.throwing }
            let ordered =
                usable.filter { ($0.kind == .enumCase && $0.parameters.isEmpty) || ($0.kind == .staticProperty && $0.result.map { own(Planner.key(of: $0)) == full } == true) }
                + usable.filter { $0.kind == .enumCase && !$0.parameters.isEmpty }
                + usable.filter { $0.kind == .initializer }
                + usable.filter { $0.kind == .staticFunction && $0.result.map { own(Planner.key(of: $0)) == full } == true }
            let shared = inherited
            let preferred = ordered.partitioned { $0.kind != .enumCase || !$0.parameters.isEmpty || !shared.contains($0.name) }
            let bare = Source.Swift.Plan.Value.bare(full)
            let isBareSpent = spent.contains(bare)
            let sorted = preferred.partitioned(first: types.shared.contains).partitioned(first: { !$0.isGated }).partitioned(first: { $0.condition == nil })
            let ranked = sorted.partitioned { declaration in
                !Planner.passed(declaration.parameters).contains { Planner.mentions(full, in: $0.parameter.type) }
            }
            for declaration in ranked.partitioned(first: { !isBareSpent || !Planner.passed($0.parameters).isEmpty }) {
                let rewrite = rewriting(declaration, binding: binding)
                guard let (list, uses, _) = self.arguments(for: declaration.parameters, rewrite: rewrite, depth: depth.next, avoiding: full) else { continue }
                let joined = list.joined(separator: ", ")
                let expression: Swift.String
                switch declaration.kind {
                case .enumCase: expression = declaration.parameters.isEmpty ? "\(written).\(declaration.name)" : "\(written).\(declaration.name)(\(joined))"
                case .staticProperty: expression = "\(written).\(declaration.name)"
                case .staticFunction: expression = "\(written).\(declaration.name)(\(joined))"
                default: expression = "\(written)(\(joined))"
                }
                if let module = declaration.module { imports.insert(module) }
                return made(normalized, type: written, expression: expression, uses: uses, bare: list.isEmpty ? bare : nil)
            }
            guard parameters.isEmpty, let literal = literal(of: full) else {
                return texted(owned, of: full, as: normalized, written: written)
                    ?? lent(of: full, as: normalized, written: written, depth: depth)
                    ?? forced(fitting.filter { $0.throwing && $0.kind == .initializer }, of: full, as: normalized, written: written, binding: binding, depth: depth)
            }
            return made(normalized, type: written, expression: literal, uses: [])
        }

        mutating func texted(
            _ declarations: [Source.Swift.Declaration],
            of full: Swift.String,
            as normalized: Swift.String,
            written: Swift.String
        ) -> Swift.String? {
            guard let known = vocabulary.texts[full.filter { $0 != "`" }] else { return nil }
            let taking = declarations.partitioned(first: { $0.condition == nil }).first { declaration in
                guard declaration.throwing, declaration.kind == .initializer, declaration.refusal == nil,
                    let parameter = declaration.parameters.first, parameter.label == known.label,
                    declaration.parameters.dropFirst().allSatisfy(\.defaulted)
                else { return false }
                let type = Source.Swift.unqualified(parameter.type)
                let isRequired = declaration.requirements.contains { requirement in
                    requirement.subject == type && requirement.protocols.contains { Source.Swift.unqualified($0) == "StringProtocol" }
                }
                return declaration.generics.allSatisfy { $0 == type && isRequired }
                    && (type == "String" || type == "some StringProtocol" || isRequired)
            }
            guard let taking else { return nil }
            if let module = taking.module { imports.insert(module) }
            let label = known.label.map { "\($0): " } ?? ""
            return made(normalized, type: written, expression: "try! \(written)(\(label)\"\(known.text)\")", uses: [])
        }

        mutating func forced(
            _ initializers: [Source.Swift.Declaration],
            of full: Swift.String,
            as normalized: Swift.String,
            written: Swift.String,
            binding: Binding,
            depth: Level
        ) -> Swift.String? {
            func maker(_ declaration: Source.Swift.Declaration, length: Swift.Int?) -> Swift.String {
                "\(full) \(declaration.spelled) \(declaration.parameters.map(\.type).joined(separator: ", ")) \(length ?? 0)"
            }
            let ordered = initializers.partitioned(first: types.shared.contains).partitioned(first: { $0.condition == nil })
            var untried = Swift.ArraySlice(
                ([nil] + Source.Swift.Standard.lengths)
                    .flatMap { length in ordered.map { (declaration: $0, length: length) } }
                    .filter { !spent.contains(maker($0.declaration, length: $0.length)) }
            )
            var chosen: (declaration: Source.Swift.Declaration, length: Swift.Int?, list: [Swift.String], uses: [Swift.String])?
            while chosen == nil, let (declaration, length) = untried.popFirst() {
                guard let (list, uses, _) = attempt(declaration, length: length, of: full, binding: binding, depth: depth) else { continue }
                chosen = (declaration, length, list, uses)
            }
            guard let (declaration, length, list, uses) = chosen else { return nil }
            if let module = declaration.module { imports.insert(module) }
            let another = untried.contains { other in
                let saved = (values, made)
                defer { (values, made) = saved }
                return attempt(other.declaration, length: other.length, of: full, binding: binding, depth: depth) != nil
            }
            return made(
                normalized,
                type: written,
                expression: "try! \(written)(\(list.joined(separator: ", ")))",
                uses: uses,
                maker: another ? maker(declaration, length: length) : nil
            )
        }

        mutating func attempt(
            _ initializer: Source.Swift.Declaration,
            length: Swift.Int?,
            of full: Swift.String,
            binding: Binding,
            depth: Level
        ) -> (arguments: [Swift.String], uses: [Swift.String], setup: [Swift.String])? {
            let rewrite = rewriting(initializer, binding: binding)
            if length != nil {
                let saved = (values, made)
                let lengthened = initializer.parameters.contains { parameter in
                    let type = rewrite(parameter.type)
                    guard Planner.isArray(type), case .name = sized(type, count: 1, depth: depth.next) else { return false }
                    return true
                }
                (values, made) = saved
                guard lengthened else { return nil }
            }
            return arguments(for: initializer.parameters, rewrite: rewrite, depth: depth.next, avoiding: full, length: length)
        }

        mutating func lent(of full: Swift.String, as normalized: Swift.String, written: Swift.String, depth: Level) -> Swift.String? {
            guard shapes[full]?.isHeldNowhere != true else { return nil }
            if makers == nil { makers = lenders }
            let wanted = Planner.stripped(Source.Swift.unqualified(normalized)).1.map(Source.Swift.normalized)
            let outer = Planner.components(of: written).dropLast().joined(separator: ".")
            for declaration in makers?[full] ?? [] {
                guard let binding = bound(outer, to: declaration, making: wanted), let owner = binding.owner else { continue }
                var uses: [Swift.String] = []
                var base = owner
                if declaration.kind == .instanceProperty || declaration.kind == .instanceFunction {
                    guard let receiver = value(of: owner, depth: depth.next) else { continue }
                    uses.append(receiver)
                    base = "Self.\(receiver)"
                }
                let rewrite = rewriting(declaration, binding: binding)
                guard let (list, others, _) = arguments(for: declaration.parameters, rewrite: rewrite, depth: depth.next, avoiding: full) else { continue }
                uses += others
                var expression = "\(base).\(declaration.name)"
                if declaration.kind == .staticFunction || declaration.kind == .instanceFunction {
                    expression += "(\(list.joined(separator: ", ")))"
                }
                if let module = declaration.module { imports.insert(module) }
                return made(normalized, type: written, expression: expression, uses: uses)
            }
            return nil
        }

        func isGeneric(_ owner: Swift.String) -> Swift.Bool {
            !frame(of: owner).components.allSatisfy { $0.parameters.isEmpty && $0.given.isEmpty }
        }

        func bound(_ outer: Swift.String, to declaration: Source.Swift.Declaration, making wanted: [Swift.String]) -> Binding? {
            guard let owner = declaration.owner, isGeneric(owner) else {
                let given = declaration.result.map { Planner.stripped(Source.Swift.unqualified($0)).1.map(Source.Swift.normalized) }
                return given == wanted ? Binding(owner: declaration.owner) : nil
            }
            let parameters = frame(of: owner).components.flatMap(\.parameters)
            let arguments = Planner.components(of: outer).flatMap { Planner.stripped($0).1 }
            guard types.canonical(Planner.key(of: outer)) == types.canonical(Planner.key(of: owner)), arguments.count == parameters.count else { return nil }
            var binding = Binding(owner: outer)
            for (parameter, argument) in zip(parameters, arguments) {
                binding.types[parameter] = argument
                binding.associated[parameter] = conformance(of: argument)?.associated ?? [:]
            }
            guard Planner.fits(owner, parameters: parameters, binding: binding),
                holds(declaration.requirements.flatMap { resolved($0, from: owner) }, binding: binding)
            else { return nil }
            return binding
        }

        var inherited: Swift.Set<Swift.String> {
            if let found = lookup.inherited { return found }
            let found = Swift.Set(
                sources.filter { types.protocols[$0.key] != nil }.values.joined()
                    .filter { $0.kind == .staticProperty }.map(\.name)
            )
            lookup.inherited = found
            return found
        }

        var lenders: [Swift.String: [Source.Swift.Declaration]] {
            var found: [Swift.String: [Source.Swift.Declaration]] = [:]
            for (owner, members) in sources.sorted(by: { $0.key < $1.key }) where !owner.isEmpty && types.protocols[owner] == nil {
                let generic = isGeneric(owner)
                for declaration in members {
                    guard [.staticProperty, .staticFunction, .instanceProperty, .instanceFunction].contains(declaration.kind),
                        let written = declaration.owner, let result = declaration.result,
                        !declaration.throwing, !declaration.isAsync, !declaration.isMutating, declaration.refusal == nil,
                        declaration.generics.isEmpty, let made = returned(result, within: written), made != owner,
                        generic
                            ? made.hasPrefix("\(owner).") && !made.dropFirst(owner.count + 1).contains(".") && !result.contains("<")
                            : frame(of: written).requirements.isEmpty
                    else { continue }
                    found[made, default: []].append(declaration)
                }
            }
            return found.mapValues { members in
                types.shared.ordered(members).partitioned { $0.kind == .staticProperty || $0.kind == .staticFunction }.partitioned { $0.condition == nil }
            }
        }

        func returned(_ result: Swift.String, within scope: Swift.String) -> Swift.String? {
            let name = Planner.key(of: result)
            var path = Planner.components(of: Planner.key(of: scope))
            while true {
                if let found = exact((path + [name]).joined(separator: ".")) { return found }
                if path.isEmpty { return nil }
                path.removeLast()
            }
        }

        func stated(_ type: Swift.String) -> (type: Swift.String, expression: Swift.String)? {
            let plain = Source.Swift.plain(type)
            if let found = given[plain] { return found }
            guard !Planner.selected(type) else { return nil }
            let ending = given.filter { $0.key.hasSuffix(".\(plain)") }
            return ending.count == 1 ? ending.first?.value : nil
        }

        func literal(of full: Swift.String) -> Swift.String? {
            let others = full.suffixes(after: ".").map(Swift.String.init).filter { !owners.contains($0) && !known.contains($0) }
            let protocols = conformed(by: Swift.Set(others + [full]))
            return Source.Swift.Standard.literal(conforming: protocols)
        }

        var conformancesByName: [Swift.String: [Source.Swift.Conformance]] {
            if let found = lookup.conforming { return found }
            let found = Swift.Dictionary(grouping: types.conformances) { types.canonical(Planner.key(of: $0.type)) }
            lookup.conforming = found
            return found
        }

        func conformed(by names: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            var conformed: Swift.Set<Swift.String> = []
            let byName = conformancesByName
            for conformance in names.flatMap({ byName[$0] ?? [] }) {
                for name in conformance.protocols {
                    if let own = resolve(protocol: name, from: conformance.scope) {
                        conformed.formUnion(lineage(own).map(Source.Swift.normalized))
                    } else {
                        conformed.insert(Source.Swift.normalized(name))
                    }
                }
            }
            return conformed
        }

        static func fits(_ owner: Swift.String, parameters: [Swift.String], binding: Binding) -> Swift.Bool {
            let (_, given) = Planner.stripped(Source.Swift.unqualified(owner))
            guard !given.isEmpty, given.count == parameters.count else { return true }
            return zip(parameters, given).allSatisfy { parameter, argument in
                binding.types[parameter].map { Source.Swift.normalized($0) == Source.Swift.normalized(argument) } == true
            }
        }

        func holds(_ requirements: [Source.Swift.Requirement], binding: Binding) -> Swift.Bool {
            for requirement in requirements {
                let subject = Planner.subject(requirement.subject, parameters: Swift.Array(binding.types.keys), protocol: false)
                let parts = subject.split(separator: ".").map(Swift.String.init)
                guard let first = parts.first, let type = binding.types[first] else { continue }
                if parts.count > 2, requirement.same == first { continue }
                var found = parts.count == 1 ? type : binding.associated[first]?[parts[1]]
                for member in parts.dropFirst(2) { found = found.flatMap { conformance(of: $0)?.associated[member] } }
                guard let concrete = found else { return false }
                if let same = requirement.same, !isSame(Planner.substitute(same, binding.named), concrete) { return false }
                if !requirement.protocols.isEmpty {
                    guard let candidate = conformance(of: concrete), Swift.Set(requirement.protocols).isSubset(of: candidate.protocols) else {
                        return false
                    }
                }
            }
            return true
        }

        func text(of name: Swift.String) -> Swift.String {
            if let text = lookup.texts[name] { return text }
            let text = value(named: name).map(told) ?? ""
            lookup.texts[name] = text
            return text
        }

        func told(_ value: Source.Swift.Plan.Value) -> Swift.String {
            var text = value.expression.replacing("try! ", with: "")
            if value.uses.isEmpty { text += ": " + Source.Swift.Declaration.identified(value.type) }
            for use in Swift.Set(value.uses).sorted() {
                text = text.replacing("Self.\(use)", with: self.text(of: use)) { _, after in after.first?.isNumber != true }
            }
            text = Source.Swift.unqualified(text)
            return text.utf8.count > 1024 ? Self.digest(text) : text
        }

        static func digest(_ text: Swift.String) -> Swift.String {
            Swift.String(text.utf8.reduce(0xCBF2_9CE4_8422_2325 as Swift.UInt64) { ($0 ^ Swift.UInt64($1)) &* 0x0100_0000_01B3 }, radix: 16)
        }

        func typeOf(_ name: Swift.String) -> Swift.String {
            value(named: name)?.type ?? ""
        }

        func value(named name: Swift.String) -> Source.Swift.Plan.Value? {
            Swift.Int(name.dropFirst("value".count)).flatMap { values.element(at: $0 - 1) }
        }

        mutating func made(
            _ key: Swift.String,
            type written: Swift.String,
            expression: Swift.String,
            uses: [Swift.String],
            maker: Swift.String? = nil,
            bare: Swift.String? = nil
        ) -> Swift.String {
            for path in Planner.paths(in: written) {
                if let module = types.modules[Source.Swift.plain(path)] { imports.insert(module) }
            }
            let name = "value\(values.count + 1)"
            values.append(.init(name: name, type: written, expression: expression, uses: uses, maker: maker, bare: bare))
            made[key] = name
            return name
        }
    }

    extension Source.Swift.Parameter {
        fileprivate func isThrowing(_ generic: Swift.String) -> Swift.Bool { type.contains("throws(\(generic))") }
    }

    extension Planner {
        static func paths(in type: Swift.String) -> [Swift.String] {
            var paths: [Swift.String] = []
            _ = substitute(type, bases: true) { path in
                paths.append(path)
                return nil
            }
            return paths
        }

        static func mentions(_ full: Swift.String, in type: Swift.String) -> Swift.Bool {
            paths(in: type).contains { full == $0 || full.hasSuffix(".\($0)") }
        }

        static func isBound(_ declaration: Source.Swift.Declaration) -> Swift.Bool {
            declaration.generics.allSatisfy { generic in
                let named = { (type: Swift.String) in paths(in: type).contains(generic) }
                let written = declaration.parameters.map { $0.type.replacing("throws(\(generic))", with: "throws") }
                return declaration.parameters.contains { $0.isThrowing(generic) }
                    && !written.contains(where: named) && declaration.result.map(named) != true
            }
        }

        static func key(of type: Swift.String) -> Swift.String {
            stripped(Source.Swift.unqualified(type)).0
        }

        static func stripped(_ type: Swift.String) -> (Swift.String, [Swift.String]) {
            guard type.utf8.contains(Swift.UInt8(ascii: "<")) else { return (type, []) }
            var name = ""
            var arguments: [Swift.String] = []
            var level = Level()
            var current = ""
            for character in type {
                switch character {
                case "<":
                    if level.isInside { current.append(character) }
                    level.enter()

                case ">":
                    level.leave()
                    if level == Level() {
                        arguments += split(current, on: ",")
                        current = ""
                    } else {
                        current.append(character)
                    }

                default:
                    if level == Level() { name.append(character) } else { current.append(character) }
                }
            }
            return (name, arguments)
        }

        static func generic(_ type: Swift.String) -> (Swift.String, [Swift.String])? {
            guard type.hasSuffix(">"), type.contains("<") else { return nil }
            let inner = type.drop { $0 != "<" }.dropFirst().dropLast()
            var level = Level()
            for character in inner {
                if character == "<" { level.enter() }
                if character == ">" {
                    guard level != Level() else { return nil }
                    level.leave()
                }
            }
            return (Swift.String(type.prefix { $0 != "<" }), split(Swift.String(inner), on: ","))
        }

        static func components(of type: Swift.String) -> [Swift.String] {
            var parts: [Swift.String] = []
            var current = ""
            var level = Level()
            for character in type {
                if character == "<" { level.enter() }
                if character == ">" { level.leave() }
                if character == ".", level == Level() {
                    parts.append(current)
                    current = ""
                } else {
                    current.append(character)
                }
            }
            parts.append(current)
            return parts
        }

        static func split(_ text: Swift.String, on separator: Swift.Character) -> [Swift.String] {
            var parts: [Swift.String] = []
            var current = ""
            var level = Level()
            var rest = text[...]
            var before: Swift.Character?
            while let character = rest.popFirst() {
                if "<([".contains(character) { level.enter() }
                if ">)]".contains(character) { level.leave() }
                let isSelector = character == ":" && (before == ":" || rest.first == ":")
                if character == separator, !isSelector, level == Level() {
                    parts.append(current.trimmed)
                    current = ""
                } else {
                    current.append(character)
                }
                before = character
            }
            if !current.allSatisfy(\.isWhitespace) { parts.append(current.trimmed) }
            return parts
        }

        static func substitute(_ type: Swift.String, bases: Swift.Bool = false, _ replace: (Swift.String) -> Swift.String?) -> Swift.String {
            var result = ""
            var path = ""
            var isSelector = false
            func end(_ character: Swift.Character) {
                if !path.isEmpty { result += character == "<" && !bases ? path : replace(path) ?? path }
                path = ""
                result.append(character)
            }
            for (shown, written) in zip(Source.Swift.masked(type) + " ", type + " ") {
                if isSelector {
                    isSelector = false
                    if written == ":" {
                        path += "::"
                        continue
                    }
                    end(":")
                }
                if shown.isLetter || shown.isNumber || "_`.".contains(shown) {
                    path.append(written)
                } else if shown == ":", !path.isEmpty {
                    isSelector = true
                } else {
                    end(written)
                }
            }
            return Swift.String(result.dropLast())
        }
    }

    extension Swift.Array {
        fileprivate func partitioned(first: (Element) -> Swift.Bool) -> Self { filter(first) + filter { !first($0) } }
    }

    extension Swift.String {
        fileprivate var trimmed: Swift.String {
            let rest = self.drop { $0.isWhitespace }
            return Swift.String(rest.dropLast(rest.reversed().prefix { $0.isWhitespace }.count))
        }
    }

    extension Written {

        var key: Swift.String { (setup + [expression]).joined(separator: "\n") }
    }

    extension Planner {

        func entry(_ declaration: Source.Swift.Declaration) -> Swift.String {
            names.name(of: declaration)
        }
    }

    private enum Sized {
        case not
        case name(Swift.String)
        case cannot(Swift.String)
    }

    extension Planner {
        static let counting: [Swift.String: Swift.String] = [
            "Int": "Int", "UInt": "UInt", "Int16": "Int16", "UInt16": "UInt16", "Int32": "Int32", "UInt32": "UInt32",
            "Int64": "Int64", "UInt64": "UInt64", "String": "String",
        ]

        fileprivate mutating func sized(_ type: Swift.String, count: Swift.Int, depth: Level) -> Sized {
            let written = type.trimmed
            let normalized = Source.Swift.normalized(written)
            let key = "\(normalized)#\(count)"
            if let name = made[key] { return .name(name) }
            if normalized == "String" {
                return .name(made(key, type: written, expression: "Swift.String(repeating: \"a\", count: \(count))", uses: []))
            }
            if normalized == "Substring" {
                return .name(made(key, type: written, expression: "Swift.Substring(Swift.String(repeating: \"a\", count: \(count)))", uses: []))
            }
            var base = ""
            var arguments: [Swift.String] = []
            if normalized.hasPrefix("["), normalized.hasSuffix("]") {
                let parts = Planner.split(Swift.String(normalized.dropFirst().dropLast()), on: ":")
                base = parts.count == 2 ? "Dictionary" : "Array"
                arguments = parts
            } else if let (name, inner) = Planner.generic(normalized), ["Array", "ContiguousArray", "ArraySlice", "Set", "Dictionary"].contains(name) {
                base = name
                arguments = inner
            } else {
                return .not
            }
            switch base {
            case "Array", "ContiguousArray", "ArraySlice":
                guard arguments.count == 1, let element = value(of: arguments[0], depth: depth.next) else {
                    return .cannot("its \(normalized) parameter has no sample value of its element type")
                }
                return .name(made(key, type: "\(base)<\(typeOf(element))>", expression: "Swift.\(base)(repeating: Self.\(element), count: \(count))", uses: [element]))

            case "Set":
                guard arguments.count == 1, let make = Planner.distinct(arguments[0]) else {
                    return .cannot("its \(normalized) parameter has no way to make \(count) distinct elements")
                }
                return .name(made(key, type: written, expression: "Swift.Set((0..<\(count)).map { \(make) })", uses: []))

            default:
                guard arguments.count == 2, let make = Planner.distinct(arguments[0]), let item = value(of: arguments[1], depth: depth.next) else {
                    return .cannot("its \(normalized) parameter has no way to make \(count) distinct keys")
                }
                return .name(
                    made(
                        key,
                        type: "Dictionary<\(arguments[0]), \(typeOf(item))>",
                        expression: "Swift.Dictionary(uniqueKeysWithValues: (0..<\(count)).map { (\(make), Self.\(item)) })",
                        uses: [item]
                    )
                )
            }
        }

        static func isArray(_ type: Swift.String) -> Swift.Bool {
            let normalized = Source.Swift.normalized(type.trimmed)
            if normalized.hasPrefix("["), normalized.hasSuffix("]") {
                return Planner.split(Swift.String(normalized.dropFirst().dropLast()), on: ":").count == 1
            }
            return Planner.generic(normalized).map { ["Array", "ContiguousArray", "ArraySlice"].contains($0.0) } == true
        }

        static func distinct(_ element: Swift.String) -> Swift.String? {
            let type = Source.Swift.normalized(element.trimmed)
            guard let name = counting[type] else { return nil }
            return name == "String" ? "Swift.String($0)" : "Swift.\(name)(truncatingIfNeeded: $0)"
        }
    }

    extension Lookup {

        static func endings(of names: Swift.Set<Swift.String>) -> [Swift.String: Swift.String?] {
            var found: [Swift.String: Swift.String?] = [:]
            for name in names {
                for ending in Swift.Set(name.suffixes(after: ".").map(Swift.String.init)) { found[ending] = found.keys.contains(ending) ? .some(nil) : name }
            }
            return found
        }
    }
#endif
