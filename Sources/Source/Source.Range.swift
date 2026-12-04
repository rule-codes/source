public import Text

extension Source {

    public struct Range: Sendable, Equatable, Hashable {

        public let file: Source.File.ID

        public let start: Text.Position

        public let end: Text.Position

        @inlinable
        public init(file: Source.File.ID, start: Text.Position, end: Text.Position) {
            self.file = file
            self.start = start
            self.end = end
        }

        @inlinable
        public init(file: Source.File.ID, start: Text.Position, count: Text.Count) {
            self.file = file
            self.start = start

            do throws(Ordinal.Error) {
                self.end = try start + Text.Offset(count)
            } catch {
                preconditionFailure("A count from a valid start position must yield a representable end position: \(error)")
            }
        }
    }
}

extension Source.Range {

    @inlinable
    public var count: Text.Count {
        do throws(Ordinal.Error) {
            return try start.distance.forward(to: end)
        } catch {
            preconditionFailure("A range's end must be reachable forward from its start: \(error)")
        }
    }

    @inlinable
    public var isEmpty: Bool {
        start == end
    }

    @inlinable
    public func contains(_ position: Text.Position) -> Bool {
        start <= position && position < end
    }

    /// The range as a range of text, without its file.
    @inlinable
    public var text: Text.Range {
        do throws(Text.Range.Error) {
            return try Text.Range(start: start, end: end)
        } catch {
            preconditionFailure("A range's end must not precede its start: \(error)")
        }
    }

    @available(*, deprecated, renamed: "text")
    @inlinable
    public var textRange: Text.Range { text }

    /// The range's start and end as positions in its file.
    @inlinable
    public var positions: (start: Source.Position, end: Source.Position) {
        (Source.Position(file: file, offset: start), Source.Position(file: file, offset: end))
    }

    @available(*, deprecated, renamed: "positions.start")
    @inlinable
    public var startPosition: Source.Position { positions.start }

    @available(*, deprecated, renamed: "positions.end")
    @inlinable
    public var endPosition: Source.Position { positions.end }
}

extension Source.Range: CustomStringConvertible {

    @inlinable
    public var description: Swift::String {
        "\(file):\(start)..<\(end)"
    }
}
