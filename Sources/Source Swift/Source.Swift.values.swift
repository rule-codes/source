#if SwiftSyntax
    public import Source
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift {
        public static func values(in text: Swift.String) -> [Swift.String: Swift.String] {
            let reader = Values(viewMode: .sourceAccurate)
            reader.walk(Parser.parse(source: text))
            return reader.found
        }
    }

    private final class Values: SyntaxVisitor {
        var found: [Swift.String: Swift.String] = [:]

        override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
            guard node.modifiers.contains(where: { $0.name.text == "static" }) else { return .skipChildren }
            for binding in node.bindings {
                guard let type = binding.typeAnnotation?.type.trimmedDescription, let value = binding.initializer?.value.trimmedDescription
                else { continue }
                if found[type] == nil { found[type] = value }
            }
            return .skipChildren
        }
    }
#endif
