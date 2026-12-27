public import Text

extension Source {

    public struct Range: Sendable, Equatable, Hashable {

        public let file: Source.File.ID

        public let text: Text.Range

        @inlinable
        public init(file: Source.File.ID, text: Text.Range) {
            self.file = file
            self.text = text
        }

        @inlinable
        public init(file: Source.File.ID, start: Text.Position, end: Text.Position) throws(Text.Range.Error) {
            self.init(file: file, text: try Text.Range(start: start, end: end))
        }

        @inlinable
        public init(file: Source.File.ID, start: Text.Position, count: Text.Count) throws(Text.Range.Error) {
            self.init(file: file, text: try Text.Range(start: start, count: count))
        }
    }
}

extension Source.Range {

    @inlinable
    public var start: Text.Position {
        text.start
    }

    @inlinable
    public var end: Text.Position {
        text.end
    }

    @inlinable
    public var count: Text.Count {
        text.count
    }

    @inlinable
    public var isEmpty: Bool {
        text.isEmpty
    }

    @inlinable
    public func contains(_ position: Text.Position) -> Bool {
        text.contains(position)
    }

    @inlinable
    public var positions: (start: Source.Position, end: Source.Position) {
        (Source.Position(file: file, offset: start), Source.Position(file: file, offset: end))
    }
}

extension Source.Range: CustomStringConvertible {

    @inlinable
    public var description: Swift::String {
        "\(file):\(text)"
    }
}
