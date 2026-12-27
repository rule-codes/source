import Byte
import Testing
import Text

@testable import Source

enum `Source.File.ID Tests` {}

extension `Source.File.ID Tests` {
    @Suite
    struct Test {
        @Test
        func `equatable`() {
            let a = Source.File.ID(0)
            let b = Source.File.ID(0)
            let c = Source.File.ID(1)
            #expect(a == b)
            #expect(a != c)
        }

        @Test
        func `comparable`() {
            let a = Source.File.ID(0)
            let b = Source.File.ID(1)
            #expect(a < b)
        }

        @Test
        func `hashable`() {
            var set: Set<Source.File.ID> = [Source.File.ID(0), Source.File.ID(0)]
            #expect(set.count == 1)
            set.insert(Source.File.ID(1))
            #expect(set.count == 2)
        }

        @Test
        func `description`() {
            #expect(Source.File.ID(3).description == "file(3)")
        }
    }
}

enum `Source.File Tests` {}

extension `Source.File Tests` {
    @Suite
    struct Test {
        @Test
        func `stores id, fileID, and filePath`() {
            let file = Source.File(
                id: Source.File.ID(0),
                fileID: "MyModule/main.swift",
                filePath: "/path/to/main.swift"
            )
            #expect(file.id == Source.File.ID(0))
            #expect(file.name.id == "MyModule/main.swift")
            #expect(file.name.path == "/path/to/main.swift")
        }

        @Test
        func `equatable`() {
            let a = Source.File(id: Source.File.ID(0), fileID: "M/a.swift", filePath: "a.swift")
            let b = Source.File(id: Source.File.ID(0), fileID: "M/a.swift", filePath: "a.swift")
            let c = Source.File(id: Source.File.ID(1), fileID: "M/b.swift", filePath: "b.swift")
            #expect(a == b)
            #expect(a != c)
        }
    }
}

enum `Source.Position Tests` {}

extension `Source.Position Tests` {
    @Suite
    struct Test {
        @Test
        func `stores file and offset`() {
            let pos = Source.Position(file: Source.File.ID(0), offset: 42)
            #expect(pos.file == Source.File.ID(0))
            #expect(pos.offset == 42)
        }

        @Test
        func `equatable`() {
            let a = Source.Position(file: Source.File.ID(0), offset: 10)
            let b = Source.Position(file: Source.File.ID(0), offset: 10)
            let c = Source.Position(file: Source.File.ID(0), offset: 20)
            let d = Source.Position(file: Source.File.ID(1), offset: 10)
            #expect(a == b)
            #expect(a != c)
            #expect(a != d)
        }

        @Test
        func `hashable`() {
            let a = Source.Position(file: Source.File.ID(0), offset: 10)
            let b = Source.Position(file: Source.File.ID(0), offset: 10)
            let set: Set<Source.Position> = [a, b]
            #expect(set.count == 1)
        }

        @Test
        func `description`() {
            let pos = Source.Position(file: Source.File.ID(2), offset: 42)
            #expect(pos.description == "file(2):42")
        }
    }
}

enum `Source.Location Tests` {}

extension `Source.Location Tests` {
    @Suite
    struct Test {
        @Test
        func `memberwise init`() {
            let location = Source.Location(
                fileID: "MyModule/File.swift",
                filePath: "/path/File.swift",
                position: Text.Location(
                    line: 10,
                    column: Text.Line.Column(_unchecked: Cardinal(5))
                )
            )
            #expect(location.file.id == "MyModule/File.swift")
            #expect(location.file.path == "/path/File.swift")
            #expect(location.position.line == 10)
        }

        @Test
        func `convenience init with Int line/column`() {
            let location = Source.Location(
                fileID: "MyModule/File.swift",
                line: 10,
                column: 5
            )
            #expect(location.line == 10)
            #expect(location.column == 5)
            #expect(location.file.path == nil)
        }

        @Test
        func `line and column accessors`() {
            let location = Source.Location(
                fileID: "M/F.swift",
                line: 42,
                column: 17
            )
            #expect(location.line == 42)
            #expect(location.column == 17)
        }

        @Test
        func `description`() {
            let location = Source.Location(
                fileID: "MyModule/File.swift",
                line: 10,
                column: 5
            )
            #expect(location.description == "MyModule/File.swift:10:5")
        }

        @Test
        func `comparable — different files`() {
            let a = Source.Location(fileID: "A/a.swift", line: 100, column: 1)
            let b = Source.Location(fileID: "B/b.swift", line: 1, column: 1)
            #expect(a < b)
        }

        @Test
        func `comparable — same file, different lines`() {
            let a = Source.Location(fileID: "M/F.swift", line: 1, column: 99)
            let b = Source.Location(fileID: "M/F.swift", line: 2, column: 1)
            #expect(a < b)
        }

        @Test
        func `comparable — same file and line, different columns`() {
            let a = Source.Location(fileID: "M/F.swift", line: 5, column: 1)
            let b = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            #expect(a < b)
        }

        @Test
        func `comparable — locations differing only in filePath are ordered`() {
            let none = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let a = Source.Location(fileID: "M/F.swift", filePath: "/a/F.swift", line: 5, column: 10)
            let b = Source.Location(fileID: "M/F.swift", filePath: "/b/F.swift", line: 5, column: 10)
            #expect(a != b)
            #expect(a < b)
            #expect(!(b < a))
            #expect(none < a)
            #expect(!(a < none))
            #expect(!(none < none))
            #expect([b, none, a].sorted() == [none, a, b])
        }

        @Test
        func `equatable`() {
            let a = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let b = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let c = Source.Location(fileID: "M/F.swift", line: 5, column: 11)
            #expect(a == b)
            #expect(a != c)
        }

        @Test
        func `hashable`() {
            let a = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let b = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let set: Set<Source.Location> = [a, b]
            #expect(set.count == 1)
        }
    }
}

enum `Source.Range Tests` {}

extension `Source.Range Tests` {
    @Suite
    struct Test {
        @Test
        func `init from start and end`() throws {
            let range = try Source.Range(file: Source.File.ID(0), start: 10, end: 20)
            #expect(range.file == Source.File.ID(0))
            #expect(range.start == 10)
            #expect(range.end == 20)
        }

        @Test
        func `init from start and count`() throws {
            let range = try Source.Range(file: Source.File.ID(0), start: 10, count: 15)
            #expect(range.end == 25)
        }

        @Test
        func `count`() throws {
            let range = try Source.Range(file: Source.File.ID(0), start: 10, end: 25)
            #expect(range.count == 15)
        }

        @Test
        func `isEmpty`() throws {
            let empty = try Source.Range(file: Source.File.ID(0), start: 10, end: 10)
            let nonEmpty = try Source.Range(file: Source.File.ID(0), start: 10, end: 11)
            #expect(empty.isEmpty)
            #expect(!nonEmpty.isEmpty)
        }

        @Test
        func `contains`() throws {
            let range = try Source.Range(file: Source.File.ID(0), start: 10, end: 20)
            #expect(range.contains(10))
            #expect(range.contains(15))
            #expect(!range.contains(20))
            #expect(!range.contains(9))
        }

        @Test
        func `text`() throws {
            let range = try Source.Range(file: Source.File.ID(0), start: 10, end: 20)
            let tr = range.text
            #expect(tr.start == 10)
            #expect(tr.end == 20)
        }

        @Test
        func `description`() throws {
            let range = try Source.Range(file: Source.File.ID(2), start: 10, end: 20)
            #expect(range.description == "file(2):10..<20")
        }

        @Test
        func `positions`() throws {
            let range = try Source.Range(file: Source.File.ID(3), start: 10, end: 20)
            #expect(range.positions.start.file == Source.File.ID(3))
            #expect(range.positions.start.offset == 10)
            #expect(range.positions.end.offset == 20)
        }

        @Test
        func `an end before the start is refused`() {
            #expect(throws: Text.Range.Error.reversed) {
                try Source.Range(file: Source.File.ID(0), start: 20, end: 10)
            }
        }

        @Test
        func `a count that runs past the last position is refused`() throws {
            let last = Text.Position(Ordinal(UInt.max))
            #expect(throws: Text.Range.Error.overflow) {
                try Source.Range(file: Source.File.ID(0), start: last, count: 1)
            }
            let widest = try Source.Range(file: Source.File.ID(0), start: 0, end: last)
            #expect(widest.count == Text.Count(Cardinal(UInt.max)))
        }
    }
}

enum `Source.Manager Tests` {}

extension `Source.Manager Tests` {
    @Suite
    struct Test {
        @Test
        func `empty manager`() {
            let manager = Source.Manager()
            #expect(manager.count == 0)
        }

        @Test
        func `register file`() {
            var manager = Source.Manager()
            let content: [Byte] = [Byte](utf8: "let x = 1")
            let file = manager.register(
                fileID: "TestModule/main.swift",
                filePath: "main.swift",
                content: content
            )
            #expect(manager.count == 1)
            #expect(file.name.id == "TestModule/main.swift")
            #expect(file.name.path == "main.swift")
            let found = manager.file(for: file.id)
            let read = manager.content(for: file.id)
            #expect(found == file)
            #expect(read == content)
        }

        @Test
        func `sequential IDs`() {
            var manager = Source.Manager()
            let id0 = manager.register(fileID: "M/a.swift", filePath: "a.swift", content: []).id
            let id1 = manager.register(fileID: "M/b.swift", filePath: "b.swift", content: []).id
            let id2 = manager.register(fileID: "M/c.swift", filePath: "c.swift", content: []).id
            #expect(id0 < id1)
            #expect(id1 < id2)
            #expect(manager.count == 3)
        }

        @Test
        func `location resolution`() throws {
            var manager = Source.Manager()

            let content: [Byte] = [Byte](utf8: "func foo() {\n    return\n}")
            let id = manager.register(
                fileID: "TestModule/test.swift",
                filePath: "test.swift",
                content: content
            ).id

            let pos1 = Source.Position(file: id, offset: .zero)
            let loc1 = try manager.location(for: pos1)
            #expect(loc1.line == 1)
            #expect(loc1.column == 1)
            #expect(loc1.file.id == "TestModule/test.swift")

            let pos2 = Source.Position(file: id, offset: 17)
            let loc2 = try manager.location(for: pos2)
            #expect(loc2.line == 2)
            #expect(loc2.column == 5)

            let pos3 = Source.Position(file: id, offset: 24)
            let loc3 = try manager.location(for: pos3)
            #expect(loc3.line == 3)
            #expect(loc3.column == 1)
        }

        @Test
        func `lazy line map computation`() {
            var manager = Source.Manager()
            let content: [Byte] = [Byte](utf8: "a\nb\nc")
            let id = manager.register(
                fileID: "M/test.swift",
                filePath: "test.swift",
                content: content
            ).id

            let map1 = manager.lines(for: id)
            #expect(map1?.count == 3)

            let map2 = manager.lines(for: id)
            #expect(map2?.count == 3)
        }

        @Test
        func `multiple files with independent line maps`() {
            var manager = Source.Manager()
            let id0 = manager.register(
                fileID: "M/a.swift",
                filePath: "a.swift",
                content: [Byte](utf8: "line1\nline2")
            ).id
            let id1 = manager.register(
                fileID: "M/b.swift",
                filePath: "b.swift",
                content: [Byte](utf8: "only one line")
            ).id

            let map0 = manager.lines(for: id0)
            let map1 = manager.lines(for: id1)
            #expect(map0?.count == 2)
            #expect(map1?.count == 1)
        }

        @Test
        func `a file of another manager is refused`() {
            var other = Source.Manager()
            other.register(fileID: "M/a.swift", filePath: "a.swift", content: [])
            let foreign = other.register(fileID: "M/b.swift", filePath: "b.swift", content: []).id

            var manager = Source.Manager()
            manager.register(fileID: "M/c.swift", filePath: "c.swift", content: [])
            let file = manager.file(for: foreign)
            let content = manager.content(for: foreign)
            let lines = manager.lines(for: foreign)
            #expect(file == nil)
            #expect(content == nil)
            #expect(lines == nil)
            #expect(throws: Source.Manager.Error.unregistered(foreign)) {
                try manager.location(for: Source.Position(file: foreign, offset: 0))
            }
        }

        @Test
        func `a column past the largest number is refused`() {
            var manager = Source.Manager()
            let id = manager.register(fileID: "M/a.swift", filePath: "a.swift", content: []).id
            let last = Source.Position(file: id, offset: Text.Position(Ordinal(UInt.max)))
            #expect(throws: Source.Manager.Error.column(.overflow)) {
                try manager.location(for: last)
            }
        }
    }
}
