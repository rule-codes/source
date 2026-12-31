#if SwiftSyntax
    internal import Source
    internal import SwiftSyntax

    extension Source.Swift.Forward.Reader {
        static func forward(of node: FunctionDeclSyntax) -> Source.Swift.Forward? {
            guard let call = only(node) else { return nil }
            if let found = choice(of: node, call: call) { return found }
            guard node.signature.effectSpecifiers?.asyncSpecifier != nil else { return nil }
            return sent(of: node, call: call) ?? delegated(of: node, call: call)
        }

        static func only(_ node: FunctionDeclSyntax) -> ExprSyntax? {
            guard let statements = node.body?.statements, statements.count == 1, let only = statements.first else { return nil }
            return called(only.item)
        }

        static func delegated(of node: FunctionDeclSyntax, call: ExprSyntax) -> Source.Swift.Forward? {
            guard let receiver = receiver(of: call) else { return nil }
            let reader = Source.Swift.Forward.Reader(node.signature.parameterClause)
            reader.walk(call)
            guard reader.isRead, !reader.takesFunction else { return nil }
            return .init(receiver: receiver, parts: reader.parts(of: call), takesFunction: false)
        }

        static func choice(of node: FunctionDeclSyntax, call: ExprSyntax) -> Source.Swift.Forward? {
            guard node.signature.returnClause != nil,
                let initializer = call.as(FunctionCallExprSyntax.self)?.calledExpression.as(MemberAccessExprSyntax.self),
                initializer.base == nil, plain(initializer.declName.baseName) == "init"
            else { return nil }
            let reader = Source.Swift.Forward.Reader(node.signature.parameterClause)
            reader.walk(call)
            guard reader.isRead else { return nil }
            return .init(receiver: nil, parts: [.result] + reader.parts(of: call), takesFunction: reader.takesFunction)
        }

        static func sent(of node: FunctionDeclSyntax, call: ExprSyntax) -> Source.Swift.Forward? {
            guard let outer = call.as(FunctionCallExprSyntax.self), outer.trailingClosure == nil,
                let member = outer.calledExpression.as(MemberAccessExprSyntax.self), let name = stored(member),
                let siblings = node.parent?.parent?.as(MemberBlockItemListSyntax.self),
                let sibling = siblings.lazy.compactMap({ $0.decl.as(FunctionDeclSyntax.self) }).first(where: { sibling in
                    plain(sibling.name) == name && sibling.modifiers.contains { $0.name.tokenKind == .keyword(.private) }
                        && sibling.signature.parameterClause.parameters.count == outer.arguments.count
                }),
                let inner = only(sibling)
            else { return nil }
            let callee = Source.Swift.Forward.Reader(sibling.signature.parameterClause)
            callee.walk(inner)
            guard callee.isRead else { return nil }
            var arguments: [[Source.Swift.Forward.Part]] = []
            var takesFunction = callee.takesFunction
            for argument in outer.arguments {
                let caller = Source.Swift.Forward.Reader(node.signature.parameterClause)
                caller.walk(argument.expression)
                guard caller.isRead else { return nil }
                takesFunction = takesFunction || caller.takesFunction
                arguments.append(caller.parts(of: argument.expression))
            }
            var parts: [Source.Swift.Forward.Part] = []
            for part in callee.parts(of: inner) {
                switch part {
                case .parameter(let place, _): parts += arguments.enumerated().filter { $0.offset == place }.flatMap(\.element)
                case .produced, .result: return nil
                case .text, .stored: parts.append(part)
                }
            }
            let used = parts.lazy.compactMap { if case .stored(let name) = $0 { name } else { nil } }.first
            return used.map { .init(receiver: $0, parts: parts, takesFunction: takesFunction) }
        }

        static func isFunction(_ type: TypeSyntax) -> Swift.Bool {
            if let attributed = type.as(AttributedTypeSyntax.self) { return isFunction(attributed.baseType) }
            return type.is(FunctionTypeSyntax.self)
        }

        static func called(_ item: CodeBlockItemSyntax.Item) -> ExprSyntax? {
            var expression = item.as(ReturnStmtSyntax.self)?.expression ?? item.as(ExprSyntax.self)
            if let sequence = expression?.as(SequenceExprSyntax.self), sequence.elements.count == 3,
                sequence.elements.first?.is(DiscardAssignmentExprSyntax.self) == true
            {
                expression = sequence.elements.last
            }
            if let attempt = expression?.as(TryExprSyntax.self), attempt.questionOrExclamationMark == nil { expression = attempt.expression }
            if let awaited = expression?.as(AwaitExprSyntax.self) { expression = awaited.expression }
            return expression
        }

        static func receiver(of call: ExprSyntax) -> Swift.String? {
            var rest = call
            var isCalled = false
            while true {
                if let function = rest.as(FunctionCallExprSyntax.self) {
                    isCalled = true
                    rest = function.calledExpression
                } else if let member = rest.as(MemberAccessExprSyntax.self), let base = member.base {
                    if let name = stored(member) { return isCalled ? name : nil }
                    rest = base
                } else {
                    return nil
                }
            }
        }

        static func stored(_ member: MemberAccessExprSyntax) -> Swift.String? {
            guard member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) else { return nil }
            return plain(member.declName.baseName)
        }

        static func plain(_ token: TokenSyntax) -> Swift.String { token.text.filter { $0 != "`" } }

        func replace(_ node: some SyntaxProtocol, with part: Source.Swift.Forward.Part) {
            spoken.formUnion(node.tokens(viewMode: .sourceAccurate).map(\.id))
            if let first = node.firstToken(viewMode: .sourceAccurate) { given[first.id] = part }
        }

        func parts(of call: ExprSyntax) -> [Source.Swift.Forward.Part] {
            var parts: [Source.Swift.Forward.Part] = []
            var text = ""
            var isApart = false
            for token in call.tokens(viewMode: .sourceAccurate) {
                if isApart || !token.leadingTrivia.isEmpty, token.tokenKind != .period, !(parts.isEmpty && text.isEmpty) { text += " " }
                isApart = !token.trailingTrivia.isEmpty
                if let part = given[token.id] {
                    if !text.isEmpty { parts.append(.text(text)) }
                    text = ""
                    parts.append(part)
                } else if !spoken.contains(token.id) {
                    text += token.text
                }
            }
            return text.isEmpty ? parts : parts + [.text(text)]
        }
    }
#endif
