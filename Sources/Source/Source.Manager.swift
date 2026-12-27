public import Byte
public import Path
public import Text

extension Source {

    public struct Manager: ~Copyable, Sendable {
        @usableFromInline
        internal var entries: [Entry]

        @inlinable
        public init() {
            self.entries = []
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
    ) -> Source.File {
        let file = Source.File(id: Source.File.ID(entries.count), fileID: fileID, filePath: filePath)
        entries.append(Entry(file: file, content: content))
        return file
    }
}

extension Source.Manager {

    @inlinable
    public var count: Cardinal {
        Cardinal(UInt(entries.count))
    }

    @inlinable
    public borrowing func file(for id: Source.File.ID) -> Source.File? {
        entry(for: id)?.file
    }

    @inlinable
    public borrowing func content(for id: Source.File.ID) -> [Byte]? {
        entry(for: id)?.content
    }

    @inlinable
    internal borrowing func entry(for id: Source.File.ID) -> Entry? {
        guard id.underlying >= 0, id.underlying < entries.count else { return nil }
        return entries[id.underlying]
    }
}

extension Source.Manager {

    @inlinable
    public mutating func lines(for id: Source.File.ID) -> Text.Line.Map? {
        guard id.underlying >= 0, id.underlying < entries.count else { return nil }
        if let existing = entries[id.underlying].map {
            return existing
        }
        let map = Text.Line.Map(scanning: entries[id.underlying].content)
        entries[id.underlying].map = map
        return map
    }

    @inlinable
    public mutating func location(
        for position: Source.Position
    ) throws(Error) -> Source.Location {
        let id = position.file
        guard let map = lines(for: id), let file = file(for: id) else { throw .unregistered(id) }
        let location: Text.Location
        do throws(Cardinal.Error) {
            location = try map.location(for: position.offset)
        } catch {
            throw .column(error)
        }
        return Source.Location(fileID: file.name.id, filePath: file.name.path, position: location)
    }
}

extension Source.Manager: Swift.Equatable {}
extension Source.Manager: Swift.Hashable {}
