#if SwiftSyntax
    public import Source
    public import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Conformance {
        public static func text(
            removingSendableFrom text: Swift.String,
            keys: Swift.Set<Swift.String>,
            emptied: Emptied = .kept
        ) -> Swift.String {
            let bytes = Swift.Array(text.utf8)
            let finder = Remover(keys: keys, emptied: emptied, bytes: bytes, viewMode: .sourceAccurate)
            finder.walk(Parser.parse(source: text))
            var kept: [Swift.UInt8] = []
            var position = 0
            for span in finder.spans.sorted(by: { $0.start < $1.start }) {
                kept += bytes.prefix(Swift.max(span.start, 0)).dropFirst(Swift.max(position, 0))
                position = Swift.max(position, span.end)
            }
            return Swift.String(decoding: kept + bytes.dropFirst(Swift.max(position, 0)), as: Swift.UTF8.self)
        }

        static func lines(holding span: Span, in bytes: [Swift.UInt8]) -> Span? {
            let newline = Swift.UInt8(ascii: "\n")
            func blank(_ byte: Swift.UInt8) -> Swift.Bool { byte == Swift.UInt8(ascii: " ") || byte == Swift.UInt8(ascii: "\t") }
            let head = bytes.prefix(Swift.max(span.start, 0))
            let before = head.dropLast(head.reversed().prefix(while: blank).count)
            let after = bytes.dropFirst(Swift.max(span.end, 0)).drop { blank($0) || $0 == Swift.UInt8(ascii: "\r") }
            guard before.last ?? newline == newline, after.first ?? newline == newline else { return nil }
            let rest = after.dropFirst()
            let isApart = before.dropLast().last == newline && rest.first ?? newline == newline
            return Span(start: before.dropLast(isApart ? 1 : 0).endIndex, end: rest.startIndex)
        }

        static func spans(removingSendableFrom clause: InheritanceClauseSyntax) -> [Span] {
            let elements = clause.inheritedTypes.map { element in
                (element: element, goes: !element.type.is(AttributedTypeSyntax.self) && key(element.type.trimmedDescription) == "Sendable")
            }
            if elements.allSatisfy(\.goes) { return [Span(start: clause.position.utf8Offset, end: clause.endPositionBeforeTrailingTrivia.utf8Offset)] }
            var spans: [Span] = []
            var comma: TokenSyntax?
            for (element, goes) in elements {
                if !goes {
                    comma = element.trailingComma
                } else if element.trailingComma != nil {
                    spans.append(Span(start: element.position.utf8Offset, end: element.endPosition.utf8Offset))
                } else if let comma {
                    spans.append(Span(start: comma.position.utf8Offset, end: element.endPositionBeforeTrailingTrivia.utf8Offset))
                }
            }
            return spans
        }
    }

    private final class Remover: SyntaxVisitor {
        let keys: Swift.Set<Swift.String>
        let emptied: Source.Swift.Conformance.Emptied
        let bytes: [Swift.UInt8]
        var names: [Swift.String] = []
        var spans: [Source.Swift.Conformance.Span] = []

        init(keys: Swift.Set<Swift.String>, emptied: Source.Swift.Conformance.Emptied, bytes: [Swift.UInt8], viewMode: SyntaxTreeViewMode) {
            self.keys = keys
            self.emptied = emptied
            self.bytes = bytes
            super.init(viewMode: viewMode)
        }

        func enter(_ name: Swift.String, clause: InheritanceClauseSyntax?) -> [Source.Swift.Conformance.Span] {
            names.append(name)
            guard let clause, keys.contains(Source.Swift.Conformance.key(names.joined(separator: "."))) else { return [] }
            return Source.Swift.Conformance.spans(removingSendableFrom: clause)
        }

        override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
            spans += enter(node.name.text, clause: node.inheritanceClause)
            return .visitChildren
        }
        override func visitPost(_ node: StructDeclSyntax) { _ = names.popLast() }

        override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
            spans += enter(node.name.text, clause: node.inheritanceClause)
            return .visitChildren
        }
        override func visitPost(_ node: EnumDeclSyntax) { _ = names.popLast() }

        override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
            let clause = node.genericWhereClause == nil ? node.inheritanceClause : nil
            let found = enter(node.extendedType.trimmedDescription, clause: clause)
            let whole = clause.map { [Source.Swift.Conformance.Span(start: $0.position.utf8Offset, end: $0.endPositionBeforeTrailingTrivia.utf8Offset)] }
            if emptied == .removed, !found.isEmpty, found == whole, node.memberBlock.members.isEmpty, node.attributes.isEmpty, node.modifiers.isEmpty,
                let lines = Source.Swift.Conformance.lines(
                    holding: .init(start: node.positionAfterSkippingLeadingTrivia.utf8Offset, end: node.endPositionBeforeTrailingTrivia.utf8Offset),
                    in: bytes
                )
            {
                spans.append(lines)
                return .skipChildren
            }
            spans += found
            return .visitChildren
        }
        override func visitPost(_ node: ExtensionDeclSyntax) { _ = names.popLast() }

        override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
        override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
        override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
        override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
    }
#endif
