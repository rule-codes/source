public import Text

extension Source {

    public struct Location: Sendable, Hashable {

        @usableFromInline
        internal let identifier: Swift::String

        @usableFromInline
        internal let path: Swift::String?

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

    @available(*, deprecated, message: "rewrite: Location.init(fileID: $0, filePath: $1, line: Text.Line.Number(UInt($2)), column: Text.Line.Column(_unchecked: Cardinal(UInt($3))))")
    @_disfavoredOverload
    @inlinable
    public init<Line: BinaryInteger, Column: BinaryInteger>(
        fileID: Swift::String,
        // swift-linter:disable:next raw concept
        // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
        filePath: Swift::String?,
        line: Line,
        column: Column
    ) {
        self.init(fileID: fileID, filePath: filePath, line: Text.Line.Number(UInt(line)), column: Text.Line.Column(_unchecked: Cardinal(UInt(column))))
    }

    @available(*, deprecated, message: "rewrite: Location.init(fileID: $0, line: Text.Line.Number(UInt($1)), column: Text.Line.Column(_unchecked: Cardinal(UInt($2))))")
    @_disfavoredOverload
    @inlinable
    public init<Line: BinaryInteger, Column: BinaryInteger>(
        fileID: Swift::String,
        line: Line,
        column: Column
    ) {
        self.init(fileID: fileID, line: Text.Line.Number(UInt(line)), column: Text.Line.Column(_unchecked: Cardinal(UInt(column))))
    }

    @available(*, deprecated, message: "rewrite: Location.init(fileID: $0, filePath: $1, line: $2, column: Text.Line.Column(_unchecked: Cardinal(UInt($3))))")
    @_disfavoredOverload
    @inlinable
    public init<Column: BinaryInteger>(
        fileID: Swift::String,
        // swift-linter:disable:next raw concept
        // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
        filePath: Swift::String?,
        line: Text.Line.Number,
        column: Column
    ) {
        self.init(fileID: fileID, filePath: filePath, line: line, column: Text.Line.Column(_unchecked: Cardinal(UInt(column))))
    }

    @available(*, deprecated, message: "rewrite: Location.init(fileID: $0, line: $1, column: Text.Line.Column(_unchecked: Cardinal(UInt($2))))")
    @_disfavoredOverload
    @inlinable
    public init<Column: BinaryInteger>(
        fileID: Swift::String,
        line: Text.Line.Number,
        column: Column
    ) {
        self.init(fileID: fileID, line: line, column: Text.Line.Column(_unchecked: Cardinal(UInt(column))))
    }
}

extension Source.Location {

    /// The compiler's two names of the location's file: its `#fileID`, and its `#filePath` where it was given.
    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var file: (id: Swift::String, path: Swift::String?) {
        (identifier, path)
    }

    @available(*, deprecated, renamed: "file.id")
    @inlinable
    public var fileID: Swift::String { identifier }

    @available(*, deprecated, renamed: "file.path")
    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var filePath: Swift::String? { path }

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
