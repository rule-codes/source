#if SwiftSyntax
    internal import Source
    internal import Source_Swift
    internal import SwiftSyntax

    extension Source.Swift.Conformance {
        final class Marks: SyntaxVisitor {
            var names: Swift.Set<Swift.String> = []

            override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
                guard Source.Swift.Conformance.key(node.calledExpression.trimmedDescription) == "CPU.Secret.mark" else { return .visitChildren }
                for argument in node.arguments { if let name = Self.name(argument.expression) { names.insert(name) } }
                if let name = Self.assigned(from: node).flatMap(Self.name) { names.insert(name) }
                return .visitChildren
            }

            static func name(_ expression: ExprSyntax) -> Swift.String? {
                if let member = expression.as(MemberAccessExprSyntax.self) {
                    let name = member.declName.baseName.text
                    guard let base = member.base, ["span", "mutableSpan", "bytes"].contains(name) else { return Source.Swift.Conformance.key(name) }
                    return base.trimmedDescription == "self" ? name : Self.name(base)
                }
                return expression.as(DeclReferenceExprSyntax.self).map { Source.Swift.Conformance.key($0.baseName.text) }
            }

            static func assigned(from call: FunctionCallExprSyntax) -> ExprSyntax? {
                var current = call.parent
                while let node = current, !node.is(CodeBlockItemSyntax.self) {
                    if let sequence = node.as(SequenceExprSyntax.self) {
                        if let left = sequence.elements.first, sequence.elements.dropFirst().first?.is(AssignmentExprSyntax.self) == true { return left }
                    }
                    current = node.parent
                }
                return nil
            }
        }
    }
#endif
