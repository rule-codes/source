public import Text

extension Source {

    public struct Location: Sendable, Hashable {

        @usableFromInline
        internal let identifier: Swift::String

        // swift-linter:disable:next raw concept
        // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
        @usableFromInline internal let path: Swift::String?

        public let position: Text.Location

        @inlinable
        public init(
            fileID: Swift::String,
            // swift-linter:disable:next raw concept
            // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
            filePath: Swift::String? = nil,
            position: Text.Location
        ) {
            self.identifier = fileID
            self.path = filePath
            self.position = position
        }

        @inlinable
        public init(
            fileID: Swift::String,
            // swift-linter:disable:next raw concept
            // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
            filePath: Swift::String? = nil,
            line: Text.Line.Number,
            column: Text.Line.Column
        ) {
            self.identifier = fileID
            self.path = filePath
            self.position = Text.Location(line: line, column: column)
        }
    }
}

extension Source.Location {

    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var file: (id: Swift::String, path: Swift::String?) {
        (identifier, path)
    }

    @inlinable
    public var line: Text.Line.Number {
        position.line
    }

    @inlinable
    public var column: Text.Line.Column {
        position.column
    }
}

extension Source.Location: Comparable {

    @inlinable
    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.identifier != rhs.identifier { return lhs.identifier < rhs.identifier }
        if lhs.position != rhs.position { return lhs.position < rhs.position }
        switch (lhs.path, rhs.path) {
        case (let left?, let right?): return left < right
        case (nil, _?): return true
        case (_?, nil), (nil, nil): return false
        }
    }
}

extension Source.Location: CustomStringConvertible {

    @inlinable
    public var description: Swift::String {
        "\(identifier):\(position.line):\(position.column)"
    }
}
