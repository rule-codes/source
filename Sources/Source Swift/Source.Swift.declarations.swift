#if SwiftSyntax
    public import Source
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift {
        public static func declarations(
            in text: Swift.String,
            traits: Swift.Set<Swift.String> = [],
            flags: Flag = .rejected
        ) -> [Declaration] {
            let reader = Reader(viewMode: .sourceAccurate)
            reader.traits = traits
            reader.flags = flags == .accepted
            reader.walk(Parser.parse(source: text))
            return reader.found
        }

        public static func distinguishing(results declarations: [Declaration]) -> [Declaration] {
            func key(_ declaration: Declaration) -> [Swift.String]? {
                switch declaration.kind {
                case .staticFunction, .instanceFunction, .freeFunction, .instanceSubscript, .staticSubscript, .infixOperator, .prefixOperator,
                    .postfixOperator:
                    var untold = declaration
                    untold.isToldByResult = false
                    let typed = declaration.parameters.map { "\($0.label ?? "_"): \($0.isInout) \($0.type)" }
                    return ["\(declaration.kind)", untold.constrained, declaration.condition ?? ""] + typed

                case .initializer, .staticProperty, .instanceProperty, .enumCase:
                    return nil
                }
            }
            var results: [[Swift.String]: Swift.Set<Swift.String>] = [:]
            for declaration in declarations where !declaration.isExcluded {
                guard let key = key(declaration) else { continue }
                results[key, default: []].insert(Declaration.compared(Declaration.stated(declaration.result)))
            }
            return declarations.map { declaration in
                var copy = declaration
                copy.isToldByResult = key(declaration).flatMap { results[$0] }.map { $0.count > 1 } ?? false
                return copy
            }
        }

        public static func shapes(in text: Swift.String) -> [Swift.String: Shape] {
            types(in: text).shapes
        }

        public static func types(in text: Swift.String) -> Types {
            let reader = Reader(viewMode: .sourceAccurate)
            reader.walk(Parser.parse(source: text))
            return .init(
                shapes: reader.shapes,
                protocols: reader.protocols,
                primaries: reader.primaries,
                conformances: reader.conformances,
                aliases: reader.aliases,
                generic: reader.generic,
                levels: reader.levels
            )
        }

        public static func imports(in text: Swift.String) -> [Swift.String] {
            Parser.parse(source: text).statements.compactMap { statement in
                statement.item.as(ImportDeclSyntax.self).flatMap(Self.module(of:))
            }
        }

        public static func passed(in text: Swift.String) -> [Swift.String] {
            modules(in: text) { decl in decl.modifiers.contains { $0.name.text == "public" } || isExported(decl) }
        }

        public static func exported(in text: Swift.String) -> [Swift.String] {
            modules(in: text, where: isExported)
        }

        private static func isExported(_ decl: ImportDeclSyntax) -> Swift.Bool {
            decl.attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "_exported" }
        }

        private static func modules(in text: Swift.String, where isShown: (ImportDeclSyntax) -> Swift.Bool) -> [Swift.String] {
            var names: [Swift.String] = []
            func visit(_ items: CodeBlockItemListSyntax) {
                for statement in items {
                    if let decl = statement.item.as(ImportDeclSyntax.self) {
                        if isShown(decl), let name = Self.module(of: decl) { names.append(name) }
                    } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                        for clause in block.clauses {
                            if case .statements(let inner) = clause.elements { visit(inner) }
                        }
                    }
                }
            }
            visit(Parser.parse(source: text).statements)
            return names
        }

        public static func guarded(
            in text: Swift.String,
            traits: Swift.Set<Swift.String> = [],
            unset: @escaping (Swift.String) -> Swift.Bool = { _ in false }
        ) -> [Swift.String] {
            var names: [Swift.String] = []
            func visit(_ items: CodeBlockItemListSyntax, inside: Swift.Bool) {
                for statement in items {
                    if let decl = statement.item.as(ImportDeclSyntax.self) {
                        guard inside, let name = Self.module(of: decl) else { continue }
                        names.append(name)
                    } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                        for clause in block.clauses {
                            let holds = clause.condition.map { Declaration.holds(Enabled(traits, unset: unset).rewrite($0).trimmedDescription) } ?? true
                            if holds != false, case .statements(let inner) = clause.elements { visit(inner, inside: true) }
                            if holds == true { break }
                        }
                    }
                }
            }
            visit(Parser.parse(source: text).statements, inside: false)
            return names
        }

        public static func written(in text: Swift.String) -> [Swift.String] {
            var names: [Swift.String] = []
            func visit(_ items: CodeBlockItemListSyntax) {
                for statement in items {
                    if let decl = statement.item.as(ImportDeclSyntax.self), decl.importKindSpecifier == nil, decl.path.count == 1,
                        let name = decl.path.first?.name.text
                    {
                        names.append(name)
                    } else if let block = statement.item.as(IfConfigDeclSyntax.self) {
                        for clause in block.clauses {
                            if case .statements(let inner) = clause.elements { visit(inner) }
                        }
                    }
                }
            }
            visit(Parser.parse(source: text).statements)
            return names
        }

        static func module(of decl: ImportDeclSyntax) -> Swift.String? {
            if decl.importKindSpecifier != nil {
                return decl.modifiers.contains { $0.name.text == "public" } ? decl.path.first?.name.text : nil
            }
            let hidden = decl.modifiers.contains { ["internal", "private", "fileprivate", "package"].contains($0.name.text) }
            guard !hidden, decl.path.count == 1 else { return nil }
            return decl.path.first?.name.text
        }

        public static func entries(recorded: Swift.Set<Swift.String>, in declarations: [Declaration]) -> [Swift.String: Swift.String] {
            let countable = declarations.filter { $0.kind != .enumCase && !$0.stored && !$0.isExcluded }
            let names = Declaration.Names(declarations)
            var entries: [Swift.String: Swift.String] = [:]
            let byRecord = Dictionary(
                countable.flatMap { declaration in names.records(of: declaration).map { ($0, declaration) } },
                uniquingKeysWith: { first, _ in first }
            )
            for record in recorded {
                entries[record] = byRecord[Declaration.compared(record)].map(names.name(of:)) ?? record
            }
            return entries
        }

        public static func masked(_ type: Swift.String) -> Swift.String {
            guard type.utf8.contains(Swift.UInt8(ascii: "`")) else { return type }
            var isQuoted = false
            return Swift.String(
                type.map { character -> Swift.Character in
                    if character == "`" { isQuoted = !isQuoted }
                    return isQuoted && character != "`" && !character.isLetter && !character.isNumber ? "_" : character
                }
            )
        }

        static func plain(_ type: Swift.String) -> Swift.String {
            let unqualified = unqualified(type)
            guard unqualified.utf8.contains(Swift.UInt8(ascii: "`")) else { return unqualified }
            return unqualified.filter { $0 != "`" }
        }

        fileprivate static func trimmed(_ text: Swift.String) -> Swift.String {
            Swift.String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
        }
    }

    private final class Reader: SyntaxVisitor {
        struct Scope {
            let name: Swift.String
            let open: Swift.Bool
            let defaultPublic: Swift.Bool
            let requirements: [Source.Swift.Requirement]
            let isClass: Swift.Bool
            var isActor = false
            var isNonisolated = false
            var isNoncopyable = false
            var isNonescapable = false
        }

        var scopes: [Scope] = []
        var traits: Swift.Set<Swift.String> = []
        var flags = false
        var found: [Source.Swift.Declaration] = []
        var shapes: [Swift.String: Source.Swift.Shape] = [:]
        var protocols: [Swift.String: [Swift.String]] = [:]
        var primaries: [Swift.String: [Swift.String]] = [:]
        var conformances: [Source.Swift.Conformance] = []
        var aliases: [Swift.String: (type: Swift.String, scope: Swift.String?)] = [:]
        var generic: [Swift.String: [Swift.String]] = [:]
        var levels: [Swift.String: [Swift.String]] = [:]

        var owner: Swift.String? {
            guard !scopes.isEmpty else { return nil }
            return scopes.map(\.name).joined(separator: ".")
        }

        var requirements: [Source.Swift.Requirement] { scopes.flatMap(\.requirements) }

        var enclosing: [Swift.String] {
            var names: [Swift.String] = []
            return scopes.map { scope in
                names.append(scope.name)
                return names.joined(separator: ".")
            }
        }

        func append(from node: some SyntaxProtocol, _ declaration: Source.Swift.Declaration) {
            var declaration = declaration
            declaration.code = node.trimmedDescription
            declaration.levels = enclosing
            declaration.isIsolable =
                [.instanceFunction, .instanceProperty, .instanceSubscript].contains(declaration.kind)
                && scopes.last?.isNonisolated != true
                && node.asProtocol((any WithModifiersSyntax).self).map { !Self.has($0.modifiers, "nonisolated") } == true
            if declaration.kind == .instanceFunction {
                declaration.forward = node.as(FunctionDeclSyntax.self).flatMap(Source.Swift.Forward.Reader.forward(of:))
            }
            found.append(declaration)
        }

        func push(
            name: Swift.String,
            modifiers: DeclModifierListSyntax,
            attributes: AttributeListSyntax,
            generics: GenericParameterClauseSyntax?,
            where clause: GenericWhereClauseSyntax?,
            inherits: InheritanceClauseSyntax? = nil,
            isClass: Swift.Bool = false,
            isActor: Swift.Bool = false,
            fields: [Swift.String: Swift.String] = [:]
        ) {
            let visible = Self.isPublic(modifiers) && !Self.hidden(attributes) && !name.hasPrefix("_")
            let enclosing = scopes.last?.open ?? true
            let (parameters, own) = Self.generics(generics, within: self.enclosing)
            let requirements = own + Self.requirements(clause, within: self.enclosing)
            let inherited = inherits.map { $0.inheritedTypes.map { $0.type.trimmedDescription } } ?? []
            var scope = Scope(name: name, open: visible && enclosing, defaultPublic: false, requirements: requirements, isClass: isClass || isActor)
            scope.isActor = isActor
            scope.isNoncopyable = inherited.contains { $0.lazy.filter { $0 != " " }.contains("~Copyable") }
            scope.isNonescapable = inherited.contains { $0.lazy.filter { $0 != " " }.contains("~Escapable") }
            let outer = owner
            scopes.append(scope)
            if let owner {
                shapes[Source.Swift.unqualified(owner)] = .init(
                    parameters: parameters,
                    requirements: self.requirements,
                    isClass: isClass || isActor,
                    isHeldNowhere: scope.isNoncopyable || scope.isNonescapable,
                    isNonescapable: scope.isNonescapable,
                    isActor: isActor,
                    fields: fields
                )
                let protocols = inherited.flatMap(Self.protocols)
                if !protocols.isEmpty { conformances.append(.init(type: Source.Swift.unqualified(owner), protocols: protocols, scope: outer)) }
            }
        }

        func pop(after members: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
            walk(members)
            _ = scopes.popLast()
            return .skipChildren
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            push(
                name: node.name.text,
                modifiers: node.modifiers,
                attributes: node.attributes,
                generics: node.genericParameterClause,
                where: node.genericWhereClause,
                inherits: node.inheritanceClause,
                fields: Self.fields(node)
            )
            derive(node)
            return pop(after: node.memberBlock)
        }

        static func fields(_ node: StructDeclSyntax) -> [Swift.String: Swift.String] {
            var fields: [Swift.String: Swift.String] = [:]
            for member in node.memberBlock.members {
                guard let variable = member.decl.as(VariableDeclSyntax.self), !has(variable.modifiers, "static") else { continue }
                for binding in variable.bindings where binding.isStored {
                    guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self), let type = binding.typeAnnotation?.type else { continue }
                    fields[pattern.identifier.text.filter { $0 != "`" }] = cleaned(type).trimmedDescription
                }
            }
            return fields
        }

        func derive(_ node: StructDeclSyntax) {
            guard let owner, scopes.last?.open == true, Self.has(node.attributes, "Memberwise") else { return }
            var fields: [Source.Swift.Parameter] = []
            for member in node.memberBlock.members {
                guard let variable = member.decl.as(VariableDeclSyntax.self), !Self.has(variable.modifiers, "static") else { continue }
                let mutable = variable.bindingSpecifier.tokenKind == .keyword(.var)
                for binding in variable.bindings where binding.isStored {
                    guard mutable || binding.initializer == nil else { continue }
                    guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self), let type = binding.typeAnnotation?.type,
                        Self.isPublic(variable.modifiers)
                    else { return }
                    let optional = mutable && type.is(OptionalTypeSyntax.self) && variable.attributes.isEmpty
                    let defaulted = binding.initializer != nil || optional || Self.has(variable.attributes, "Default")
                    fields.append(parameter(label: pattern.identifier.text, type: type, defaulted: defaulted))
                }
            }
            var derived = Source.Swift.Declaration(kind: .initializer, owner: owner, name: "init", parameters: fields, result: owner, stored: true, requirements: requirements)
            derived.levels = enclosing
            found.append(derived)
        }

        static func has(_ attributes: AttributeListSyntax, _ name: Swift.String) -> Swift.Bool {
            attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == name }
        }

        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            push(
                name: node.name.text,
                modifiers: node.modifiers,
                attributes: node.attributes,
                generics: node.genericParameterClause,
                where: node.genericWhereClause,
                inherits: node.inheritanceClause
            )
            return pop(after: node.memberBlock)
        }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
            push(
                name: node.name.text,
                modifiers: node.modifiers,
                attributes: node.attributes,
                generics: node.genericParameterClause,
                where: node.genericWhereClause,
                inherits: node.inheritanceClause,
                isClass: true
            )
            return pop(after: node.memberBlock)
        }

        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
            push(
                name: node.name.text,
                modifiers: node.modifiers,
                attributes: node.attributes,
                generics: node.genericParameterClause,
                where: node.genericWhereClause,
                inherits: node.inheritanceClause,
                isActor: true
            )
            return pop(after: node.memberBlock)
        }

        override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
            var embeddedOnly = false
            var earlier: [Swift.String] = []
            for clause in node.clauses {
                let enabled = clause.condition.map { traits.isEmpty ? $0.trimmedDescription : Enabled(traits).rewrite($0).trimmedDescription }
                let written = enabled.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                let condition = written.map { $0.filter { !$0.isWhitespace } }
                let platform = written.flatMap { Source.Swift.Declaration.isPlatform($0, literals: !traits.isEmpty, flags: flags) ? $0 : nil }
                defer { if let platform { earlier.append("!(\(platform))") } }
                if condition == "hasFeature(Embedded)" {
                    continue
                }
                if !embeddedOnly {
                    let start = found.count
                    walk(clause)
                    let terms = earlier + (platform.map { ["(\($0))"] } ?? [])
                    if !terms.isEmpty {
                        for index in start..<found.count {
                            found[index].condition = (terms + (found[index].condition.map { [$0] } ?? [])).joined(separator: " && ")
                        }
                    }
                }
                if condition == "!hasFeature(Embedded)" { embeddedOnly = true }
            }
            return .skipChildren
        }

        override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = (owner.map { "\($0)." } ?? "") + node.name.text
            let inherited = node.inheritanceClause.map { $0.inheritedTypes.flatMap { Self.protocols($0.type.trimmedDescription) } } ?? []
            protocols[Source.Swift.plain(name)] = inherited
            if let clause = node.primaryAssociatedTypeClause {
                primaries[Source.Swift.plain(name)] = clause.primaryAssociatedTypes.map(\.name.text)
            }
            return .skipChildren
        }

        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            let name = (owner.map { "\($0)." } ?? "") + node.name.text
            aliases[Source.Swift.plain(name)] = (node.initializer.value.trimmedDescription, owner)
            levels[Source.Swift.plain(name)] = enclosing
            if let clause = node.genericParameterClause {
                generic[Source.Swift.plain(name)] = clause.parameters.map { $0.name.text }
            }
            return .skipChildren
        }

        override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            guard scopes.isEmpty else { return .skipChildren }
            let requirements = Self.requirements(node.genericWhereClause, within: [node.extendedType.trimmedDescription])
            if let clause = node.inheritanceClause {
                let protocols = clause.inheritedTypes.flatMap { Self.protocols($0.type.trimmedDescription) }
                let type = Source.Swift.unqualified(node.extendedType.trimmedDescription)
                conformances.append(.init(type: type, protocols: protocols, requirements: requirements, scope: type))
            }
            var scope = Scope(
                name: node.extendedType.trimmedDescription,
                open: !Self.hidden(node.attributes) && !Self.isPrivate(node.modifiers),
                defaultPublic: Self.isPublic(node.modifiers),
                requirements: requirements,
                isClass: false
            )
            scope.isNonisolated = Self.has(node.modifiers, "nonisolated")
            scopes.append(scope)
            return pop(after: node.memberBlock)
        }

        func memberIsPublic(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            guard let scope = scopes.last else { return Self.isPublic(modifiers) }
            guard scope.open else { return false }
            if Self.isPublic(modifiers) { return true }
            return scope.defaultPublic && !Self.hasAccess(modifiers)
        }

        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
            guard memberIsPublic(node.modifiers), !Self.hidden(node.attributes) else { return .skipChildren }
            let name = node.name.text
            guard !name.hasPrefix("_") else { return .skipChildren }
            let isStatic = Self.has(node.modifiers, "static") || Self.has(node.modifiers, "class")
            let kind: Source.Swift.Declaration.Kind
            if !Self.isIdentifier(name) {
                let arity = node.signature.parameterClause.parameters.count
                if Self.has(node.modifiers, "prefix") {
                    kind = .prefixOperator
                } else if Self.has(node.modifiers, "postfix") {
                    kind = .postfixOperator
                } else if arity == 2 {
                    kind = .infixOperator
                } else {
                    return .skipChildren
                }
            } else {
                kind = scopes.isEmpty ? .freeFunction : isStatic ? .staticFunction : .instanceFunction
            }
            let (generics, own) = Self.generics(node.genericParameterClause, within: enclosing)
            let isMutating = Self.has(node.modifiers, "mutating") || Self.has(node.modifiers, "consuming")
            var refusal = Self.genericRefusal(node.genericParameterClause)
            if refusal == nil { refusal = isolation(node.modifiers, isStatic: isStatic) }
            if refusal == nil, Self.has(node.modifiers, "consuming"), scopes.last?.isNoncopyable == true {
                refusal = "consumes a noncopyable value, which a count cannot call twice"
            }
            let result = node.signature.returnClause.map { resolved(Self.cleaned($0.type).trimmedDescription) }
            let parameters = parameters(node.signature.parameterClause)
            guard !Self.never(result), !parameters.contains(where: { Self.never($0.type) }) else { return .skipChildren }
            append(
                from: node,
                .init(
                    kind: kind,
                    owner: owner,
                    name: name,
                    parameters: parameters,
                    result: result,
                    throwing: node.signature.effectSpecifiers?.throwsClause != nil,
                    generics: generics,
                    requirements: requirements + own + Self.requirements(node.genericWhereClause, within: enclosing),
                    refusal: refusal ?? Self.resultRefusal(result),
                    isMutating: isMutating,
                    isAsync: node.signature.effectSpecifiers?.asyncSpecifier != nil
                )
            )
            return .skipChildren
        }

        func isolation(_ modifiers: DeclModifierListSyntax, isStatic: Swift.Bool) -> Swift.String? {
            guard scopes.last?.isActor == true, !isStatic, !Self.has(modifiers, "nonisolated") else { return nil }
            return Source.Swift.Declaration.isolated
        }

        override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
            guard let owner, memberIsPublic(node.modifiers), !Self.hidden(node.attributes) else { return .skipChildren }
            let (generics, own) = Self.generics(node.genericParameterClause, within: enclosing)
            var refusal = Self.genericRefusal(node.genericParameterClause)
            if refusal == nil, scopes.last?.isNonescapable == true { refusal = "makes a nonescapable value, which a count cannot keep" }
            append(
                from: node,
                .init(
                    kind: .initializer,
                    owner: owner,
                    name: "init",
                    parameters: parameters(node.signature.parameterClause),
                    result: owner,
                    isOfClass: scopes.last?.isClass == true,
                    throwing: node.signature.effectSpecifiers?.throwsClause != nil,
                    failable: node.optionalMark != nil,
                    generics: generics,
                    requirements: requirements + own + Self.requirements(node.genericWhereClause, within: enclosing),
                    refusal: refusal,
                    isAsync: node.signature.effectSpecifiers?.asyncSpecifier != nil,
                    unpacked: Self.packed(node.genericParameterClause) && scopes.last?.isNonescapable != true
                )
            )
            return .skipChildren
        }

        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            guard let owner, memberIsPublic(node.modifiers), !Self.hidden(node.attributes) else { return .skipChildren }
            let isStatic = Self.has(node.modifiers, "static") || Self.has(node.modifiers, "class")
            for binding in node.bindings {
                guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
                let name = pattern.identifier.text
                guard !name.hasPrefix("_") else { continue }
                let computed = binding.accessorBlock != nil
                guard computed || isStatic else { continue }
                let declared = binding.typeAnnotation.map { resolved(Self.cleaned($0.type).trimmedDescription) }
                let inferred = binding.initializer.flatMap { Self.inferred($0.value, owner: owner) }
                let result = declared ?? inferred
                guard !Self.never(result) else { continue }
                var refusal = isolation(node.modifiers, isStatic: isStatic)
                if refusal == nil, result == nil { refusal = "its type is not written" }
                if refusal == nil, binding.accessorBlock.map(Self.lends) == true {
                    refusal = "lends a value of what it mutates, which a count cannot keep"
                }
                let effects = Self.effects(binding.accessorBlock)
                append(
                    from: node,
                    .init(
                        kind: isStatic ? .staticProperty : .instanceProperty,
                        owner: owner,
                        name: name,
                        parameters: [],
                        result: result,
                        stored: !computed,
                        throwing: effects.throwing,
                        requirements: requirements,
                        refusal: refusal ?? Self.resultRefusal(result),
                        isAsync: effects.async
                    )
                )
            }
            return .skipChildren
        }

        override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
            guard let owner, let scope = scopes.last, scope.open else { return .skipChildren }
            for element in node.elements {
                let parameters: [Source.Swift.Parameter] =
                    element.parameterClause?.parameters.map { parameter in
                        let label = parameter.firstName?.text
                        return self.parameter(label: label == "_" ? nil : label, type: parameter.type, defaulted: parameter.defaultValue != nil)
                    } ?? []
                var made = Source.Swift.Declaration(kind: .enumCase, owner: owner, name: element.name.text, parameters: parameters, result: owner, requirements: requirements)
                made.levels = enclosing
                found.append(made)
            }
            return .skipChildren
        }

        override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
            guard scopes.last != nil, memberIsPublic(node.modifiers), !Self.hidden(node.attributes) else { return .skipChildren }
            let isStatic = Self.has(node.modifiers, "static") || Self.has(node.modifiers, "class")
            let (generics, own) = Self.generics(node.genericParameterClause, within: enclosing)
            let result = resolved(Self.cleaned(node.returnClause.type).trimmedDescription)
            guard !Self.never(result) else { return .skipChildren }
            let refusal = Self.genericRefusal(node.genericParameterClause) ?? isolation(node.modifiers, isStatic: isStatic)
            let effects = Self.effects(node.accessorBlock)
            let parameters = node.parameterClause.parameters.map { parameter in
                let label = parameter.secondName == nil || parameter.firstName.text == "_" ? nil : parameter.firstName.text
                return self.parameter(label: label, type: parameter.type, defaulted: parameter.defaultValue != nil)
            }
            append(
                from: node,
                .init(
                    kind: isStatic ? .staticSubscript : .instanceSubscript,
                    owner: owner,
                    name: "subscript",
                    parameters: parameters,
                    result: result,
                    throwing: effects.throwing,
                    generics: generics,
                    requirements: requirements + own + Self.requirements(node.genericWhereClause, within: enclosing),
                    refusal: refusal ?? Self.resultRefusal(result),
                    isAsync: effects.async
                )
            )
            return .skipChildren
        }

        static func resultRefusal(_ result: Swift.String?) -> Swift.String? {
            guard let result else { return nil }
            if result.contains("Unsafe") { return "returns an unsafe value" }
            if result.contains("~Copyable") || result.contains("~Escapable") { return "returns a noncopyable value" }
            return nil
        }

        static func never(_ type: Swift.String?) -> Swift.Bool {
            type.map { Source.Swift.normalized($0) == "Never" } ?? false
        }

        func resolved(_ type: Swift.String) -> Swift.String {
            guard let owner, type.contains("Self") else { return type }
            var result = ""
            var word = ""
            for character in type + " " {
                if character.isLetter || character.isNumber || character == "_" {
                    word.append(character)
                    continue
                }
                result += word == "Self" ? owner : word
                word = ""
                result.append(character)
            }
            return Swift.String(result.dropLast())
        }

        func parameters(_ clause: FunctionParameterClauseSyntax) -> [Source.Swift.Parameter] {
            clause.parameters.map { parameter in
                let label = parameter.firstName.text
                return self.parameter(label: label == "_" ? nil : label, type: parameter.type, defaulted: parameter.defaultValue != nil)
            }
        }

        func parameter(label: Swift.String?, type written: TypeSyntax, defaulted: Swift.Bool) -> Source.Swift.Parameter {
            var type = written
            var isInout = false
            var autoclosure = false
            while let attributed = type.as(AttributedTypeSyntax.self) {
                if attributed.specifiers.trimmedDescription.contains("inout") { isInout = true }
                if attributed.attributes.contains(where: { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure" }) {
                    autoclosure = true
                }
                type = attributed.baseType
            }
            if autoclosure, let function = type.as(FunctionTypeSyntax.self) {
                return .init(label: label, type: resolved(Self.cleaned(function.returnClause.type).trimmedDescription), defaulted: defaulted)
            }
            return .init(
                label: label,
                type: resolved(type.trimmedDescription),
                defaulted: defaulted || type.is(PackExpansionTypeSyntax.self),
                closure: closure(type),
                isInout: isInout
            )
        }

        func closure(_ type: TypeSyntax) -> Source.Swift.Closure? {
            var type = Self.cleaned(type)
            if let optional = type.as(OptionalTypeSyntax.self) { type = Self.cleaned(optional.wrappedType) }
            if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
                type = Self.cleaned(only.type)
            }
            guard let function = type.as(FunctionTypeSyntax.self) else { return nil }
            return .init(arity: function.parameters.count, result: resolved(Self.cleaned(function.returnClause.type).trimmedDescription))
        }

        static func cleaned(_ type: TypeSyntax) -> TypeSyntax {
            guard let attributed = type.as(AttributedTypeSyntax.self) else { return type }
            return cleaned(attributed.baseType)
        }

        static func generics(_ clause: GenericParameterClauseSyntax?, within levels: [Swift.String]) -> ([Swift.String], [Source.Swift.Requirement]) {
            guard let clause else { return ([], []) }
            var names: [Swift.String] = []
            var requirements: [Source.Swift.Requirement] = []
            for parameter in clause.parameters {
                let name = parameter.name.text
                names.append(name)
                if parameter.specifier?.tokenKind == .keyword(.let) {
                    requirements.append(.init(subject: name, same: Source.Swift.Requirement.unstated))
                } else if let inherited = parameter.inheritedType {
                    requirements.append(.init(subject: name, protocols: protocols(inherited.trimmedDescription), within: levels))
                }
            }
            return (names, requirements)
        }

        static func genericRefusal(_ clause: GenericParameterClauseSyntax?) -> Swift.String? {
            guard let clause else { return nil }
            return clause.parameters.contains { $0.specifier != nil } ? "a value generic or a parameter pack" : nil
        }

        static func packed(_ clause: GenericParameterClauseSyntax?) -> Swift.Bool {
            clause?.parameters.allSatisfy { $0.specifier?.tokenKind == .keyword(.each) } ?? false
        }

        static func requirements(_ clause: GenericWhereClauseSyntax?, within levels: [Swift.String]) -> [Source.Swift.Requirement] {
            guard let clause else { return [] }
            return clause.requirements.map { element in
                switch element.requirement {
                case .conformanceRequirement(let conformance):
                    return .init(subject: conformance.leftType.trimmedDescription, protocols: protocols(conformance.rightType.trimmedDescription), within: levels)

                case .sameTypeRequirement(let same):
                    return .init(subject: same.leftType.trimmedDescription, same: same.rightType.trimmedDescription, within: levels)

                case .layoutRequirement(let layout):
                    return .init(subject: layout.type.trimmedDescription, protocols: [layout.layoutSpecifier.text])
                }
            }
        }

        static func protocols(_ text: Swift.String) -> [Swift.String] {
            text.split(separator: "&")
                .map { Source.Swift.normalized(Source.Swift.trimmed(Swift.String($0))) }
                .filter { !$0.hasPrefix("~") && !$0.isEmpty }
        }

        static func inferred(_ value: ExprSyntax, owner: Swift.String) -> Swift.String? {
            if let call = value.as(FunctionCallExprSyntax.self) {
                let called = call.calledExpression.trimmedDescription
                if called == ".init" || called == "Self" || called == "Self.init" || called == owner { return owner }
            }
            return nil
        }

        static func lends(_ block: AccessorBlockSyntax) -> Swift.Bool {
            guard case .accessors(let accessors) = block.accessors else { return false }
            return accessors.contains { ["_read", "read"].contains($0.accessorSpecifier.text) && $0.modifiers.contains { $0.name.text == "mutating" } }
        }

        static func effects(_ block: AccessorBlockSyntax?) -> (throwing: Swift.Bool, async: Swift.Bool) {
            guard case .accessors(let accessors) = block?.accessors,
                let getter = accessors.first(where: { $0.accessorSpecifier.text == "get" })
            else { return (false, false) }
            return (getter.effectSpecifiers?.throwsClause != nil, getter.effectSpecifiers?.asyncSpecifier != nil)
        }

        static func has(_ modifiers: DeclModifierListSyntax, _ name: Swift.String) -> Swift.Bool {
            modifiers.contains { $0.name.text == name }
        }

        static func isPublic(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            modifiers.contains { ($0.name.text == "public" || $0.name.text == "open") && $0.detail == nil }
        }

        static func isPrivate(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            modifiers.contains { ["private", "fileprivate", "internal", "package"].contains($0.name.text) }
        }

        static func hasAccess(_ modifiers: DeclModifierListSyntax) -> Swift.Bool {
            modifiers.contains { ["private", "fileprivate", "internal", "package", "public", "open"].contains($0.name.text) && $0.detail == nil }
        }

        static func isIdentifier(_ name: Swift.String) -> Swift.Bool {
            name.first.map { $0 == "`" || $0 == "_" || $0.isLetter } == true
        }

        static func hidden(_ attributes: AttributeListSyntax) -> Swift.Bool {
            for element in attributes {
                guard let attribute = element.as(AttributeSyntax.self) else { continue }
                let name = attribute.attributeName.trimmedDescription
                if name == "_spi" || name == "_disfavoredOverload" { return true }
                if name == "available", let text = attribute.arguments?.trimmedDescription,
                    ["deprecated", "unavailable", "obsoleted"].contains(where: text.contains)
                {
                    return true
                }
            }
            return false
        }
    }
#endif
