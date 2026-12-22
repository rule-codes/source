public import Path

extension Source {

    public struct File: Sendable, Equatable {

        public let id: Self.ID

        @usableFromInline
        internal let identifier: Swift::String

        @usableFromInline internal let path: Path

        @inlinable
        package init(id: Self.ID, fileID: Swift::String, filePath: Path) {
            self.id = id
            self.identifier = fileID
            self.path = filePath
        }
    }
}

extension Source.File {

    @inlinable
    public var name: (id: Swift::String, path: Path) {
        (identifier, path)
    }
}

extension Source.File: Swift.Hashable {}
