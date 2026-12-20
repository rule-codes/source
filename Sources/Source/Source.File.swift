extension Source {

    public struct File: Sendable, Equatable {

        public let id: Self.ID

        @usableFromInline
        internal let identifier: Swift::String

        // swift-linter:disable:next raw concept
        // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
        @usableFromInline internal let path: Swift::String

        @inlinable
        // swift-linter:disable:next raw concept
        // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
        package init(id: Self.ID, fileID: Swift::String, filePath: Swift::String) {
            self.id = id
            self.identifier = fileID
            self.path = filePath
        }
    }
}

extension Source.File {

    @inlinable
    // swift-linter:disable:next raw concept
    // REASON: The compiler's #filePath text, carried verbatim for diagnostics and SwiftSyntax. It may name no file, as a control's or macro's does, so Path, which refuses empty text, isn't its owner.
    public var name: (id: Swift::String, path: Swift::String) {
        (identifier, path)
    }
}
