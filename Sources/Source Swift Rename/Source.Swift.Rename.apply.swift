#if SwiftSyntax
    public import Source
    public import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Rename {
        public static func apply(modules: [Swift.String: Swift.String], to text: Swift.String) -> Swift.String {
            guard !modules.isEmpty else { return text }
            let tree = Parser.parse(source: text)
            var edits: [Source.Swift.Rename.Edit] = []
            var taken: Swift.Set<Swift.String> = []
            for token in tree.tokens(viewMode: .sourceAccurate) {
                guard let new = modules[token.text] else { continue }
                let next = token.nextToken(viewMode: .sourceAccurate)
                let imported =
                    token.parent?.is(ImportPathComponentSyntax.self) == true
                    && token.parent?.previousToken(viewMode: .sourceAccurate)?.tokenKind != .period
                let selected = next?.tokenKind == .colonColon
                let qualified =
                    next?.tokenKind == .period && token.text.contains("_")
                    && token.previousToken(viewMode: .sourceAccurate)?.tokenKind != .period
                guard imported || selected || qualified else { continue }
                if imported { taken.insert(new) }
                edits.append(
                    .init(
                        start: token.positionAfterSkippingLeadingTrivia.utf8Offset,
                        end: token.endPositionBeforeTrailingTrivia.utf8Offset,
                        text: new
                    )
                )
            }
            guard !edits.isEmpty else { return text }
            return Self.imports(in: Source.Swift.Rename.Edit.applied(edits, to: text), of: taken)
        }

        static func imports(in text: Swift.String, of modules: Swift.Set<Swift.String>) -> Swift.String {
            let tree = Parser.parse(source: text)
            var kept: [Swift.String: CodeBlockItemSyntax] = [:]
            var edits: [Source.Swift.Rename.Edit] = []
            let bytes = [Swift.UInt8](text.utf8)
            for item in tree.statements {
                guard let declaration = item.item.as(ImportDeclSyntax.self), declaration.importKindSpecifier == nil else { continue }
                let module = declaration.path.trimmedDescription
                guard modules.contains(module) else { continue }
                guard let earlier = kept[module] else {
                    kept[module] = item
                    continue
                }
                let stated = !declaration.modifiers.isEmpty
                let earlierStated = earlier.item.as(ImportDeclSyntax.self)?.modifiers.isEmpty == false
                let removed = stated && !earlierStated ? earlier : item
                if removed.id == earlier.id { kept[module] = item }
                let first = removed.position.utf8Offset == 0
                let start = first ? removed.positionAfterSkippingLeadingTrivia : removed.position
                var end = removed.endPosition.utf8Offset
                if first, bytes.indices.contains(end), bytes[end] == Swift.UInt8(ascii: "\n") { end &+= 1 }
                edits.append(.init(start: start.utf8Offset, end: end, text: ""))
            }
            return Source.Swift.Rename.Edit.applied(edits, to: text)
        }
    }
#endif
