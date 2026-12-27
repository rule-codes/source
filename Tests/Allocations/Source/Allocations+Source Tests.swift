#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import Path
    import Source
    import Testing
    import Text

    extension Allocations {
        // SAFETY: set up once here; the tests only read it, one at a time, inside the allocation recorder.
        nonisolated(unsafe) static var manager = Source.Manager()

        static let file: Source.File.ID = Self.manager.register(fileID: "a", filePath: "/a", content: [])

        static let other: Source.File.ID = Self.manager.register(fileID: "b", filePath: "/b", content: [])

        static let path: Path = "/c"

        static let content: [Byte] = "a\nb".utf8.map(Byte.init(bitPattern:))

        static let location = Source.Location(
            fileID: "a",
            filePath: "/a",
            line: Text.Line.Number(1),
            column: Text.Line.Column(_unchecked: Cardinal.one)
        )

        static let range = Source.Range(file: Self.file, start: Text.Position(Ordinal(1)), end: Text.Position(Ordinal(2)))

        @Test
        func `Source File ID less than makes no allocation`() {
            Self.record("Source.File.ID.<(_:_:)", expected: 0) { Benchmark.consume(Self.file < Self.other) }
        }

        @Test
        func `Source File ID description makes at most one allocation`() {
            Self.record("Source.File.ID.description", expected: 1) { Benchmark.consume(Self.file.description) }
        }

        @Test
        func `Source File name makes no allocation`() {
            Self.record("Source.File.name", expected: 0) { Benchmark.consume(Self.manager.file(for: Self.file).name) }
        }

        @Test
        func `Source Manager register makes no allocation`() {
            var manager = Source.Manager()
            for _ in 0..<9 { manager.register(fileID: "z", filePath: "/z", content: []) }
            Self.record("Source.Manager.register(fileID:filePath:content:)", expected: 0) {
                Benchmark.consume(manager.register(fileID: "c", filePath: Self.path, content: Self.content))
            }
        }

        @Test
        func `Source Manager content makes no allocation`() {
            Self.record("Source.Manager.content(for:)", expected: 0) { Benchmark.consume(Self.manager.content(for: Self.file)) }
        }

        @Test
        func `Source Manager file makes no allocation`() {
            Self.record("Source.Manager.file(for:)", expected: 0) { Benchmark.consume(Self.manager.file(for: Self.file)) }
        }

        @Test
        func `Source Manager lines makes no allocation`() {
            Self.record("Source.Manager.lines(for:)", expected: 0) { Benchmark.consume(Self.manager.lines(for: Self.file)) }
        }

        @Test
        func `Source Manager location makes no allocation`() {
            Self.record("Source.Manager.location(for:)", expected: 0) {
                do { Benchmark.consume(try Self.manager.location(for: Source.Position(file: Self.file, offset: Text.Position(Ordinal(0))))) } catch {}
            }
        }

        @Test
        func `Source Position init makes no allocation`() {
            Self.record("Source.Position.init(file:offset:)", expected: 0) {
                Benchmark.consume(Source.Position(file: Self.file, offset: Text.Position(Ordinal(3))))
            }
        }

        @Test
        func `Source Position description makes at most one allocation`() {
            Self.record("Source.Position.description", expected: 1) {
                Benchmark.consume(Source.Position(file: Self.file, offset: Text.Position(Ordinal(3))).description)
            }
        }

        @Test
        func `Source Range init with a count makes no allocation`() {
            Self.record("Source.Range.init(file:start:count:)", expected: 0) {
                Benchmark.consume(Source.Range(file: Self.file, start: Text.Position(Ordinal(1)), count: Text.Count(Cardinal(2))))
            }
        }

        @Test
        func `Source Range init with an end makes no allocation`() {
            Self.record("Source.Range.init(file:start:end:)", expected: 0) {
                Benchmark.consume(Source.Range(file: Self.file, start: Text.Position(Ordinal(1)), end: Text.Position(Ordinal(2))))
            }
        }

        @Test
        func `Source Range contains makes no allocation`() {
            Self.record("Source.Range.contains(_:)", expected: 0) { Benchmark.consume(Self.range.contains(Text.Position(Ordinal(1)))) }
        }

        @Test
        func `Source Range count makes no allocation`() {
            Self.record("Source.Range.count", expected: 0) { Benchmark.consume(Self.range.count) }
        }

        @Test
        func `Source Range description makes at most one allocation`() {
            Self.record("Source.Range.description", expected: 1) { Benchmark.consume(Self.range.description) }
        }

        @Test
        func `Source Range isEmpty makes no allocation`() {
            Self.record("Source.Range.isEmpty", expected: 0) { Benchmark.consume(Self.range.isEmpty) }
        }

        @Test
        func `Source Range positions makes no allocation`() {
            Self.record("Source.Range.positions", expected: 0) { Benchmark.consume(Self.range.positions) }
        }

        @Test
        func `Source Range text makes no allocation`() {
            Self.record("Source.Range.text", expected: 0) { Benchmark.consume(Self.range.text) }
        }

        @Test
        func `Source Location less than makes no allocation`() {
            Self.record("Source.Location.<(_:_:)", expected: 0) { Benchmark.consume(Self.location < Self.location) }
        }

        @Test
        func `Source Location init with a line and column makes no allocation`() {
            Self.record("Source.Location.init(fileID:filePath:line:column:)", expected: 0) {
                Benchmark.consume(
                    Source.Location(fileID: "a", filePath: Self.path, line: Text.Line.Number(2), column: Text.Line.Column(_unchecked: Cardinal(3)))
                )
            }
        }

        @Test
        func `Source Location init with a position makes no allocation`() {
            Self.record("Source.Location.init(fileID:filePath:position:)", expected: 0) {
                Benchmark.consume(Source.Location(fileID: "a", filePath: Self.path, position: Self.location.position))
            }
        }

        @Test
        func `Source Location column makes no allocation`() {
            Self.record("Source.Location.column", expected: 0) { Benchmark.consume(Self.location.column) }
        }

        @Test
        func `Source Location description makes at most one allocation`() {
            Self.record("Source.Location.description", expected: 1) { Benchmark.consume(Self.location.description) }
        }

        @Test
        func `Source Location file makes no allocation`() {
            Self.record("Source.Location.file", expected: 0) { Benchmark.consume(Self.location.file) }
        }

        @Test
        func `Source Location line makes no allocation`() {
            Self.record("Source.Location.line", expected: 0) { Benchmark.consume(Self.location.line) }
        }
    }
#endif
