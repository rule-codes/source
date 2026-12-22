#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Source
    import Source_Standard_Library_Integration
    import Testing
    import Text

    extension Allocations {
        static let location = Source.Location(
            fileID: "a",
            filePath: "/a",
            line: Text.Line.Number(1),
            column: Text.Line.Column(_unchecked: Cardinal.one)
        )

        @Test
        func `Source Location encode makes at most one allocation`() {
            // CEILING: A keyed container keeps its concrete container in one object, so the encoder makes it.
            Self.record("Source.Location.encode(to:)", expected: 1) {
                do {
                    try Self.location.encode(to: Allocations.Encoder())
                } catch {}
            }
        }

        @Test
        func `Source Location decode makes at most two allocations`() {
            // CEILING: A keyed container keeps its concrete container in one object, and the path keeps its text in one buffer.
            Self.record("Source.Location.init(from:)", expected: 2) {
                do {
                    Benchmark.consume(try Source.Location(from: Allocations.Decoder()))
                } catch {}
            }
        }
    }
#endif
