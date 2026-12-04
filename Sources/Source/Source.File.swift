extension Source {

    public struct File: Sendable, Equatable {

        public let id: Self.ID

        @usableFromInline
        internal let identifier: Swift::String

        @usableFromInline
        internal let path: Swift::String

        @inlinable
        package init(id: Self.ID, fileID: Swift::String, filePath: Swift::String) {
            self.id = id
            self.identifier = fileID
            self.path = filePath
        }
    }
}

extension Source.File {

    /// The compiler's two names of the file: its `#fileID` and its `#filePath`.
    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var name: (id: Swift::String, path: Swift::String) {
        (identifier, path)
    }

    @available(*, deprecated, renamed: "name.id")
    @inlinable
    public var fileID: Swift::String { identifier }

    @available(*, deprecated, renamed: "name.path")
    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var filePath: Swift::String { path }
}
