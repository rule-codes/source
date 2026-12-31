#if SwiftSyntax
    internal import Source
    internal import Source_Swift
    internal import SwiftSyntax

    extension Source.Swift.Rename {
        final class Dropper: SyntaxRewriter {
            let names: Swift.Set<Swift.String>
            var done = false

            init(_ names: Swift.Set<Swift.String>) {
                self.names = names
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax {
                guard !done else { return ExprSyntax(node) }
                done = true
                let kept = node.arguments.map(\.self).filter { !names.contains($0.expression.trimmedDescription) }
                guard kept.count != node.arguments.count else { return ExprSyntax(node) }
                let last = kept.last?.id
                let arguments = kept.map { argument in
                    var written = argument
                    if argument.id == last { written.trailingComma = nil }
                    return written
                }
                return ExprSyntax(node.with(\.arguments, LabeledExprListSyntax(arguments)))
            }
        }
    }
#endif
