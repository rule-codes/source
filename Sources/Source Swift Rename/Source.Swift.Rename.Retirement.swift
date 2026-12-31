#if SwiftSyntax
    public import Source
    public import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Rename {
        public struct Retirement: Sendable, Hashable {
            public let text: Swift.String
            public let deleted: [Source.Swift.Rename.Forwarder]
            public let kept: [Source.Swift.Rename.Forwarder]
            public let empty: Swift.Bool
        }

        public static func retire(_ text: Swift.String, keeping used: Swift.Set<Source.Swift.Rename.Forwarder.Key>, marker: Swift.String) -> Retirement {
            let tree = Parser.parse(source: text)
            let converter = SourceLocationConverter(fileName: "", tree: tree)
            let retirer = Retirer(used: used, marker: marker, converter: converter)
            let rewritten = retirer.rewrite(Syntax(tree))
            guard !retirer.deleted.isEmpty, let file = rewritten.as(SourceFileSyntax.self) else {
                return .init(text: text, deleted: [], kept: retirer.kept, empty: false)
            }
            let empty = file.statements.allSatisfy { $0.item.is(ImportDeclSyntax.self) }
            return .init(text: file.description, deleted: retirer.deleted, kept: retirer.kept, empty: empty)
        }
    }

    private final class Retirer: SyntaxRewriter {
        let used: Swift.Set<Source.Swift.Rename.Forwarder.Key>
        let marker: Swift.String
        let converter: SourceLocationConverter
        var deleted: [Source.Swift.Rename.Forwarder] = []
        var kept: [Source.Swift.Rename.Forwarder] = []

        init(used: Swift.Set<Source.Swift.Rename.Forwarder.Key>, marker: Swift.String, converter: SourceLocationConverter) {
            self.used = used
            self.marker = marker
            self.converter = converter
            super.init(viewMode: .sourceAccurate)
        }

        private func retires(_ declaration: DeclSyntax) -> Swift.Bool {
            guard let forwarder = Source.Swift.Rename.Forwarder.forwarder(declaration, marker: marker, converter: converter) else { return false }
            if used.contains(forwarder.key) {
                kept.append(forwarder)
                return false
            }
            deleted.append(forwarder)
            return true
        }

        private func emptied(_ declaration: DeclSyntax, before: Swift.Int) -> Swift.Bool {
            guard deleted.count > before, let extensionDecl = declaration.as(ExtensionDeclSyntax.self) else { return false }
            return extensionDecl.inheritanceClause == nil && extensionDecl.memberBlock.members.isEmpty
        }

        override func visit(_ node: MemberBlockItemListSyntax) -> MemberBlockItemListSyntax {
            var items: [MemberBlockItemSyntax] = []
            for item in node where !retires(item.decl) { items.append(super.visit(item)) }
            return MemberBlockItemListSyntax(items)
        }

        override func visit(_ node: CodeBlockItemListSyntax) -> CodeBlockItemListSyntax {
            var items: [CodeBlockItemSyntax] = []
            for item in node {
                let before = deleted.count
                if case .decl(let declaration) = item.item, retires(declaration) { continue }
                let visited = super.visit(item)
                if case .decl(let declaration) = visited.item, emptied(declaration, before: before) { continue }
                items.append(visited)
            }
            return CodeBlockItemListSyntax(items)
        }
    }
#endif
