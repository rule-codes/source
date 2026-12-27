public import Byte
public import Path
public import Text

extension Source {

    public struct Manager: ~Copyable, Sendable {
        @usableFromInline
        internal var files: [Source.File]

        @usableFromInline
        internal var contents: [[Byte]]

        @usableFromInline
        internal var maps: [Text.Line.Map?]

        @inlinable
        public init() {
            self.files = []
            self.contents = []
            self.maps = []
        }
    }
}

extension Source.Manager {

    @inlinable
    @discardableResult
    public mutating func register(
        fileID: Swift::String,
        filePath: Path,
        content: [Byte]
    ) -> Source.File.ID {
        let id = Source.File.ID(files.count)
        let file = Source.File(id: id, fileID: fileID, filePath: filePath)
        files.append(file)
        contents.append(content)
        maps.append(nil)
        return id
    }
}

extension Source.Manager {

    @inlinable
    public var count: Cardinal {
        Cardinal(UInt(files.count))
    }

    @inlinable
    public borrowing func file(for id: Source.File.ID) -> Source.File {
        files[id.underlying]
    }

    @inlinable
    public borrowing func content(for id: Source.File.ID) -> [Byte] {
        contents[id.underlying]
    }
}

extension Source.Manager {

    @inlinable
    public mutating func lines(for id: Source.File.ID) -> Text.Line.Map {
        if let existing = maps[id.underlying] {
            return existing
        }
        let map = Text.Line.Map(scanning: contents[id.underlying])
        maps[id.underlying] = map
        return map
    }

    @inlinable
    public mutating func location(
        for position: Source.Position
    ) throws(Cardinal.Error) -> Source.Location {
        let file = file(for: position.file)
        let map = lines(for: position.file)
        let textLocation = try map.location(for: position.offset)
        return Source.Location(
            fileID: file.name.id,
            filePath: file.name.path,
            position: textLocation
        )
    }
}

extension Source.Manager: Swift.Equatable {}
extension Source.Manager: Swift.Hashable {}
