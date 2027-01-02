#if SwiftSyntax
    internal import Path
    internal import Source
    internal import Source_Swift
    internal import SwiftSyntax

    extension Source.Swift.Conformance {
        final class Reader: SyntaxVisitor {
            struct Scope {
                let name: Swift.String
                let open: Swift.Bool
                let defaultPublic: Swift.Bool
                var requirements: [Swift.String] = []
            }

            let file: Path::Path
            var reading = Source.Swift.Conformance.Reading()
            var scopes: [Scope] = []
            var conditions: [Swift.String] = []
            var traited = false
            var clause: Swift.Int?
            var guards: [Swift.String] = []

            let traits: Swift.Set<Swift.String>

            init(file: Path::Path, traits: Swift.Set<Swift.String>, viewMode: SyntaxTreeViewMode) {
                self.file = file
                self.traits = traits
                super.init(viewMode: viewMode)
            }

            var nesting: Swift.String { scopes.map(\.name).joined(separator: ".") }

            func type(
                name: Swift.String,
                kind: Source.Swift.Conformance.Subject.Kind,
                modifiers: DeclModifierListSyntax,
                attributes: AttributeListSyntax,
                generics: GenericParameterClauseSyntax?,
                where clause: GenericWhereClauseSyntax?,
                inherits: InheritanceClauseSyntax?,
                members: MemberBlockSyntax,
                written: Swift.String
            ) {
                let full = (scopes.isEmpty ? "" : nesting + ".") + name
                let parameters = remember(full, generics: generics, where: clause)
                reading.stored.append(Self.stored(Source.Swift.Conformance.key(full), in: members))
                let enclosing = scopes.last
                let marked = Self.has(modifiers, ["public", "open"])
                let visible =
                    (marked || (enclosing?.defaultPublic == true && !Self.has(modifiers, Self.access)))
                    && (enclosing?.open ?? true) && !Self.hidden(attributes) && !name.hasPrefix("_")
                scopes.append(.init(name: name, open: visible, defaultPublic: false))
                let (declared, sendable) = Self.protocols(inherits)
                reading.inherited[Source.Swift.Conformance.key(full), default: []].formUnion(declared)
                guard visible else { return }
                let items = Self.items(members.members)
                reading.subjects.append(
                    .init(
                        name: full,
                        kind: kind,
                        file: file,
                        frozen: attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "frozen" },
                        parameters: parameters,
                        inhabited: kind == .struct || items.contains { $0.is(EnumCaseDeclSyntax.self) },
                        condition: Self.condition(conditions),
                        clause: self.clause,
                        nested: guards.isEmpty ? nil : guards.joined(separator: " && "),
                        holdsWeakly: Self.holdsWeakly(items),
                        deinitializes: items.contains { $0.is(DeinitializerDeclSyntax.self) },
                        attributes: Self.names(of: attributes),
                        declared: declared,
                        sendableWritten: sendable,
                        written: sendable ? [written] : []
                    )
                )
            }

            func remember(
                _ full: Swift.String,
                generics: GenericParameterClauseSyntax?,
                where clause: GenericWhereClauseSyntax?
            ) -> [Swift.String]? {
                let parameters: [Swift.String]? =
                    generics.map { clause in
                        clause.parameters.contains { $0.specifier.map { $0.text != "let" } ?? false }
                            ? nil : clause.parameters.map { $0.specifier == nil ? $0.name.text : Source.Swift.Conformance.value + $0.name.text }
                    } ?? []
                reading.shapes[Source.Swift.Conformance.key(full)] = parameters
                reading.requirements[Source.Swift.Conformance.key(full)] = Self.requirements(generics, where: clause)
                reading.constraints[Source.Swift.Conformance.key(full)] = Self.constraints(generics, where: clause) + scopes.flatMap(\.requirements)
                return parameters
            }

            override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
                type(
                    name: node.name.text,
                    kind: .struct,
                    modifiers: node.modifiers,
                    attributes: node.attributes,
                    generics: node.genericParameterClause,
                    where: node.genericWhereClause,
                    inherits: node.inheritanceClause,
                    members: node.memberBlock,
                    written: Self.written(node, before: node.memberBlock)
                )
                return .visitChildren
            }
            override func visitPost(_ node: StructDeclSyntax) { _ = scopes.popLast() }

            override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
                type(
                    name: node.name.text,
                    kind: .enum,
                    modifiers: node.modifiers,
                    attributes: node.attributes,
                    generics: node.genericParameterClause,
                    where: node.genericWhereClause,
                    inherits: node.inheritanceClause,
                    members: node.memberBlock,
                    written: Self.written(node, before: node.memberBlock)
                )
                return .visitChildren
            }
            override func visitPost(_ node: EnumDeclSyntax) { _ = scopes.popLast() }

            override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
                let full = (scopes.isEmpty ? "" : nesting + ".") + node.name.text
                _ = remember(full, generics: node.genericParameterClause, where: node.genericWhereClause)
                if node.genericParameterClause == nil { reading.classes[Source.Swift.Conformance.key(full)] = full }
                return .skipChildren
            }

            override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
                let full = (scopes.isEmpty ? "" : nesting + ".") + node.name.text
                _ = remember(full, generics: node.genericParameterClause, where: node.genericWhereClause)
                return .skipChildren
            }
            override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
                let leaves = Leaves(viewMode: viewMode)
                leaves.walk(node.initializer.value)
                let full = (scopes.isEmpty ? "" : nesting + ".") + node.name.text
                reading.aliases[Source.Swift.Conformance.key(full), default: []] += leaves.types
                return .skipChildren
            }
            override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
                reading.protocols.insert(Source.Swift.Conformance.key((scopes.isEmpty ? "" : nesting + ".") + node.name.text))
                return .skipChildren
            }
            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                if node.name.text == "==", !scopes.isEmpty { reading.equated.insert(Source.Swift.Conformance.key(nesting)) }
                return member(node)
            }
            override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { member(node) }
            override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
                if node.path.trimmedDescription == "SwiftSyntax" { reading.importsSyntax = true }
                if let module = node.path.first?.name.text, !Self.has(node.modifiers, ["private", "fileprivate", "internal", "package"]) {
                    reading.modules[file, default: []].insert(module)
                }
                return .skipChildren
            }

            func member(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
                guard !scopes.isEmpty else { return .skipChildren }
                let marks = Marks(viewMode: viewMode)
                marks.walk(node)
                if !marks.names.isEmpty { reading.marked[Source.Swift.Conformance.key(nesting), default: []].formUnion(marks.names) }
                return .skipChildren
            }
            override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

            override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
                let extended = node.extendedType.trimmedDescription
                guard scopes.isEmpty else {
                    scopes.append(.init(name: extended, open: false, defaultPublic: false))
                    return .skipChildren
                }
                if node.inheritanceClause != nil {
                    let (protocols, sendable) = Self.protocols(node.inheritanceClause)
                    reading.extensions.append(
                        .init(
                            type: Source.Swift.Conformance.key(extended),
                            protocols: protocols,
                            sendableWritten: sendable && node.genericWhereClause == nil && !traited,
                            written: Self.written(node, before: node.memberBlock),
                            classed: Self.classed(node.genericWhereClause)
                        )
                    )
                }
                scopes.append(
                    .init(
                        name: extended,
                        open: !Self.hidden(node.attributes) && !Self.has(node.modifiers, ["private", "fileprivate", "internal", "package"]),
                        defaultPublic: Self.has(node.modifiers, ["public"]),
                        requirements: Self.requirements(extending: node.genericWhereClause)
                    )
                )
                return .visitChildren
            }
            override func visitPost(_ node: ExtensionDeclSyntax) { _ = scopes.popLast() }

            override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
                var earlier: [Swift.String] = []
                var embeddedOnly = false
                let outer = (traited: traited, clause: clause, guards: guards)
                defer { (traited, clause, guards) = outer }
                var refused: [Swift.String] = []
                for (clause, next) in zip(node.clauses, node.clauses.dropFirst().map(\.poundKeyword) + [node.poundEndif]) {
                    let written = clause.condition.map { $0.trimmedDescription.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                    if scopes.isEmpty {
                        self.clause = reading.clauses.count
                        reading.clauses.append(next.positionAfterSkippingLeadingTrivia.utf8Offset)
                    } else {
                        guards = outer.guards + refused + (written.map { ["(\($0))"] } ?? [])
                    }
                    if let written { refused.append("!(\(written))") }
                    let compact = written.map { $0.filter { !$0.isWhitespace } }
                    let untraited = written.flatMap { Source.Swift.Declaration.isPlatform($0) ? $0 : nil }
                    let platform =
                        untraited
                        ?? written.flatMap { traits.isEmpty ? nil : Source.Swift.Declaration.platform($0, enabling: traits) }
                    defer { if let platform { earlier.append("!(\(platform))") } }
                    if let compact, untraited == nil, !compact.contains("hasFeature(") { traited = true }
                    if compact == "hasFeature(Embedded)" { continue }
                    if !embeddedOnly {
                        let saved = conditions
                        conditions += earlier + (platform.map { ["(\($0))"] } ?? [])
                        walk(clause)
                        conditions = saved
                    }
                    if compact == "!hasFeature(Embedded)" { embeddedOnly = true }
                }
                return .skipChildren
            }

            static func condition(_ terms: [Swift.String]) -> Swift.String? {
                let joined = terms.joined(separator: " && ")
                return terms.isEmpty || Source.Swift.Declaration.holds(joined) == true ? nil : joined
            }

            static func requirements(_ generics: GenericParameterClauseSyntax?, where clause: GenericWhereClauseSyntax?) -> [Swift.String] {
                guard let generics else { return [] }
                return generics.parameters.map { parameter in
                    var required = parameter.inheritedType?.trimmedDescription ?? ""
                    for element in clause?.requirements ?? [] {
                        if case .conformanceRequirement(let conformance) = element.requirement,
                            conformance.leftType.trimmedDescription == parameter.name.text
                        {
                            required += " & " + conformance.rightType.trimmedDescription
                        }
                    }
                    return required
                }
            }

            static func constraints(_ generics: GenericParameterClauseSyntax?, where clause: GenericWhereClauseSyntax?) -> [Swift.String] {
                let names = Swift.Set(generics?.parameters.map(\.name.text) ?? [])
                return (clause?.requirements ?? []).compactMap { element in
                    if case .conformanceRequirement(let conformance) = element.requirement,
                        names.contains(conformance.leftType.trimmedDescription)
                    {
                        return nil
                    }
                    return element.requirement.trimmedDescription.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                }
            }

            static func requirements(extending clause: GenericWhereClauseSyntax?) -> [Swift.String] {
                (clause?.requirements ?? []).compactMap { element in
                    guard case .conformanceRequirement(let conformance) = element.requirement else {
                        return element.requirement.trimmedDescription.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                    }
                    let required = Source.Swift.Conformance.unsuppressed(conformance.rightType.trimmedDescription)
                    return required.isEmpty ? nil : "\(conformance.leftType.trimmedDescription): \(required.joined(separator: " & "))"
                }
            }

            static func classed(_ clause: GenericWhereClauseSyntax?) -> Swift.Set<Swift.String> {
                Swift.Set(
                    (clause?.requirements ?? []).compactMap { element in
                        guard case .conformanceRequirement(let conformance) = element.requirement,
                            Source.Swift.Conformance.key(conformance.rightType.trimmedDescription) == "AnyObject"
                        else { return nil }
                        return conformance.leftType.trimmedDescription
                    }
                )
            }

            static let access = ["private", "fileprivate", "internal", "package", "public", "open"]

            static func has(_ modifiers: DeclModifierListSyntax, _ names: [Swift.String]) -> Swift.Bool {
                modifiers.contains { names.contains($0.name.text) && $0.detail == nil }
            }

            static func names(of attributes: AttributeListSyntax) -> Swift.Set<Swift.String> {
                attributes.reduce(into: []) { names, element in
                    names.insert(Source.Swift.Conformance.key(element.as(AttributeSyntax.self)?.attributeName.trimmedDescription ?? element.trimmedDescription))
                }
            }

            static func hidden(_ attributes: AttributeListSyntax) -> Swift.Bool {
                attributes.contains { element in
                    guard let attribute = element.as(AttributeSyntax.self) else { return false }
                    let name = attribute.attributeName.trimmedDescription
                    if name == "_spi" { return true }
                    guard name == "available", let text = attribute.arguments?.trimmedDescription else { return false }
                    return text.contains("deprecated") || text.contains("unavailable") || text.contains("obsoleted")
                }
            }

            static func written(_ node: some SyntaxProtocol, before members: MemberBlockSyntax) -> Swift.String {
                node.tokens(viewMode: .sourceAccurate).prefix { $0.position < members.position }.map(\.text).joined(separator: " ")
            }

            static func stored(_ owner: Swift.String, in block: MemberBlockSyntax) -> Source.Swift.Conformance.Stored {
                let leaves = Leaves(viewMode: .sourceAccurate)
                var names: Swift.Set<Swift.String> = []
                for item in items(block.members) {
                    if let variable = item.as(VariableDeclSyntax.self), !Self.has(variable.modifiers, ["static", "class", "lazy"]) {
                        for binding in variable.bindings where Self.stores(binding) {
                            names.insert(Source.Swift.Conformance.key(binding.pattern.trimmedDescription))
                            if let annotation = binding.typeAnnotation { leaves.walk(annotation.type) }
                        }
                    } else if let cases = item.as(EnumCaseDeclSyntax.self) {
                        for parameter in cases.elements.compactMap(\.parameterClause).flatMap(\.parameters) { leaves.walk(parameter.type) }
                    }
                }
                return .init(owner: owner, names: names, types: leaves.types, end: block.rightBrace.positionAfterSkippingLeadingTrivia.utf8Offset)
            }

            static func items(_ members: MemberBlockItemListSyntax) -> [DeclSyntax] {
                members.flatMap { member in
                    guard let config = member.decl.as(IfConfigDeclSyntax.self) else { return [member.decl] }
                    return config.clauses.compactMap { $0.elements?.as(MemberBlockItemListSyntax.self) }.flatMap(items)
                }
            }

            static func stores(_ binding: PatternBindingSyntax) -> Swift.Bool {
                switch binding.accessorBlock?.accessors {
                case nil: true
                case .getter: false
                case .accessors(let accessors): accessors.allSatisfy { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
                }
            }

            static func holdsWeakly(_ members: [DeclSyntax]) -> Swift.Bool {
                members.lazy.compactMap { $0.as(VariableDeclSyntax.self)?.modifiers.map(\.name.text) }
                    .contains { !$0.contains("static") && ($0.contains("weak") || $0.contains("unowned")) }
            }

            static func protocols(_ clause: InheritanceClauseSyntax?) -> (names: Swift.Set<Swift.String>, sendable: Swift.Bool) {
                guard let clause else { return ([], false) }
                var names: Swift.Set<Swift.String> = []
                var sendable = false
                for inherited in clause.inheritedTypes {
                    if let attributed = inherited.type.as(AttributedTypeSyntax.self) {
                        names.insert(Source.Swift.Conformance.key(attributed.baseType.trimmedDescription))
                        continue
                    }
                    for part in inherited.type.trimmedDescription.split(separator: "&") {
                        let name = Source.Swift.Conformance.key(Swift.String(part))
                        guard !name.hasPrefix("~"), !name.isEmpty else { continue }
                        names.insert(name)
                        if name == "Sendable" { sendable = true }
                    }
                }
                return (names, sendable)
            }
        }
    }
#endif
