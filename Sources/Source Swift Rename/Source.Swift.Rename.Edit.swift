#if SwiftSyntax
    public import Source
    public import Source_Swift
    public import SwiftSyntax

    extension Source.Swift.Rename {
        public struct Edit: Sendable, Hashable {
            let start: Swift.Int
            let end: Swift.Int
            let text: Swift.String
        }
    }

    extension Source.Swift.Rename.Edit {
        public init(replacing node: some SyntaxProtocol, with text: Swift.String) {
            self.init(
                start: node.positionAfterSkippingLeadingTrivia.utf8Offset,
                end: node.endPositionBeforeTrailingTrivia.utf8Offset,
                text: text
            )
        }

        public init(removing node: some SyntaxProtocol) {
            self.init(start: node.position.utf8Offset, end: node.endPosition.utf8Offset, text: "")
        }

        public static func applied(_ edits: [Self], to text: Swift.String) -> Swift.String {
            var rest = Swift.ArraySlice(text.utf8)
            var pieces: [Swift.ArraySlice<Swift.UInt8>] = []
            for edit in edits.sorted(by: { ($0.start, $0.end) > ($1.start, $1.end) }) where 0 <= edit.start && edit.start <= edit.end && edit.end <= rest.count {
                pieces.append(rest.dropFirst(edit.end))
                pieces.append(Swift.ArraySlice(edit.text.utf8))
                rest = rest.prefix(edit.start)
            }
            let bytes = ([rest] + pieces.reversed()).joined()
            return Swift.String(decoding: bytes, as: Swift.UTF8.self)
        }
    }
#endif
