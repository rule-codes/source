#if SwiftSyntax
    internal import Source
    internal import Source_Swift
    internal import SwiftSyntax

    extension Source.Swift.Conformance {
        final class Leaves: SyntaxVisitor {
            var types: [Swift.String] = []

            override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
                types.append(node.trimmedDescription)
                return .visitChildren
            }

            override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
                types.append(node.trimmedDescription)
                if let arguments = node.genericArgumentClause { walk(arguments) }
                return .skipChildren
            }

            override func visit(_ node: FunctionTypeSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
            override func visit(_ node: SomeOrAnyTypeSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
            override func visit(_ node: MetatypeTypeSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
            override func visit(_ node: AttributeListSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
        }
    }
#endif
