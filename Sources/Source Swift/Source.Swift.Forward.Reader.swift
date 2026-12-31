#if SwiftSyntax
    internal import Source
    internal import SwiftSyntax

    extension Source.Swift.Forward {
        final class Reader: SyntaxVisitor {
            let parameters: [Swift.String: Source.Swift.Forward.Part]
            let functions: Swift.Set<Swift.Int>
            var given: [SyntaxIdentifier: Source.Swift.Forward.Part] = [:]
            var spoken: Swift.Set<SyntaxIdentifier> = []
            var closed: [Swift.Set<Swift.String>] = []
            var takesFunction = false
            var isRead = true

            init(_ clause: FunctionParameterClauseSyntax) {
                let named = clause.parameters.enumerated().map { place, parameter in
                    let name = Self.plain(parameter.secondName ?? parameter.firstName)
                    return (name, Source.Swift.Forward.Part.parameter(place, fallback: parameter.defaultValue?.value.trimmedDescription))
                }
                self.parameters = Swift.Dictionary(named) { first, _ in first }
                self.functions = Swift.Set(clause.parameters.enumerated().filter { Self.isFunction($0.element.type) }.map(\.offset))
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
                guard let name = Self.stored(node) else { return .visitChildren }
                replace(node, with: .stored(name))
                return .skipChildren
            }

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                guard let called = node.calledExpression.as(DeclReferenceExprSyntax.self),
                    case .parameter(let place, _)? = parameters[Self.plain(called.baseName)], functions.contains(place)
                else { return .visitChildren }
                replace(node, with: .produced(place))
                takesFunction = true
                return .skipChildren
            }

            override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
                if node.parent?.as(MemberAccessExprSyntax.self)?.declName.id == node.id { return .skipChildren }
                let name = Self.plain(node.baseName)
                if closed.contains(where: { $0.contains(name) }) || (!closed.isEmpty && name.hasPrefix("$")) { return .skipChildren }
                if let parameter = parameters[name] {
                    replace(node, with: parameter)
                } else if name.first?.isUppercase != true || name == "Self" {
                    isRead = false
                }
                return .skipChildren
            }

            override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
                takesFunction = true
                var names: Swift.Set<Swift.String> = []
                switch node.signature?.parameterClause {
                case .simpleInput(let list): names.formUnion(list.map { Self.plain($0.name) })

                case .parameterClause(let clause): names.formUnion(clause.parameters.map { Self.plain($0.secondName ?? $0.firstName) })

                case nil: break
                }
                closed.append(names)
                return .visitChildren
            }

            override func visitPost(_: ClosureExprSyntax) { _ = closed.popLast() }
        }
    }
#endif
