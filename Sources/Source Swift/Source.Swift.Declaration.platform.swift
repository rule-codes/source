#if SwiftSyntax
    public import Source
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Declaration {
        public static func platform(_ condition: Swift.String, enabling traits: Swift.Set<Swift.String>) -> Swift.String? {
            let enabled = Enabled(traits).rewrite(Parser.parse(source: condition)).description
            return isPlatform(enabled, literals: true) ? enabled : nil
        }
    }

    final class Enabled: SyntaxRewriter {
        let traits: Swift.Set<Swift.String>
        let unset: (Swift.String) -> Swift.Bool

        init(_ traits: Swift.Set<Swift.String>, unset: @escaping (Swift.String) -> Swift.Bool = { _ in false }) {
            self.traits = traits
            self.unset = unset
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
            let isTrait = traits.contains(node.baseName.text)
            guard node.argumentNames == nil, isTrait || unset(node.baseName.text) else { return ExprSyntax(node) }
            let literal = BooleanLiteralExprSyntax(literal: .keyword(isTrait ? .true : .false))
            return ExprSyntax(literal.with(\.leadingTrivia, node.leadingTrivia).with(\.trailingTrivia, node.trailingTrivia))
        }

        override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax { ExprSyntax(node) }
    }
#endif
