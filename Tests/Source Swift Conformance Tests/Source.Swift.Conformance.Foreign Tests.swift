#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Foreign Tests` {
        static func held(_ text: Swift.String, _ type: Swift.String, for conformance: Source.Swift.Conformance.Name) -> Swift.Set<Swift.String> {
            held(.init(text, file: "Sources/Kit/Kit.swift"), type, for: conformance)
        }

        static func held(_ reading: Source.Swift.Conformance.Reading, _ type: Swift.String, for conformance: Source.Swift.Conformance.Name) -> Swift.Set<Swift.String> {
            Swift.Set(reading.resolved.filter { $0.name == type }.flatMap { reading.held(of: $0, for: conformance) }.map(\.name))
        }

        @Test func `what a type stores is named through types of the package and typealiases, up to a declared conformance`() {
            let text = """
                public struct Information { internal var cValue: siginfo_t }
                public struct Handle: ~Copyable { internal let rawValue: Darwin.pthread_t }
                public struct Outer { let inner: Information; let native: Native; let whole: Whole; let box: Box<Int> }
                public struct Whole: Equatable { let c: Glibc::stat }
                typealias Native = Swift.Optional<mode_t>
                final class Box<T> { var file: FILE }
                """
            #expect(Self.held(text, "Information", for: .sendable) == ["siginfo_t"])
            #expect(Self.held(text, "Handle", for: .equatable) == ["pthread_t"])
            #expect(Self.held(text, "Handle", for: .hashable) == ["pthread_t"])
            #expect(Self.held(text, "Outer", for: .equatable) == ["Optional", "mode_t", "Int", "siginfo_t"])
            #expect(Self.held(text, "Outer", for: .sendable) == ["Optional", "mode_t", "Int", "siginfo_t", "stat"])
        }

        @Test func `what two files declare of one name is held together`() {
            var reading = Source.Swift.Conformance.Reading(
                "struct Part { var file: FILE }\ntypealias Native = FILE\npublic struct Whole { let part: Part }\npublic struct Named { let native: Native }",
                file: "Sources/Kit/One.swift"
            )
            reading.merge(.init("struct Part: Equatable { var status: stat }\ntypealias Native = stat", file: "Sources/Kit/Two.swift"))
            #expect(Self.held(reading, "Named", for: .sendable) == ["FILE", "stat"])
            #expect(Self.held(reading, "Whole", for: .sendable) == ["FILE", "stat"])
            #expect(Self.held(reading, "Whole", for: .equatable).isEmpty)
        }

        @Test func `a conformance that one of several extensions declares ends the search`() {
            let text = "struct Leaf { var file: FILE }\nextension Leaf: Hashable {}\nextension Leaf: Other {}\npublic struct Tree { let leaf: Leaf }"
            #expect(Self.held(text, "Tree", for: .hashable).isEmpty)
            #expect(Self.held(text, "Tree", for: .sendable) == ["FILE"])
        }

        @Test func `a name is looked up in the types around it, and one with a dot also under the types that hold it`() {
            let text = """
                public struct Outer { typealias Native = FILE; let native: Native }
                public struct Deep { struct Middle { struct End { var status: stat } } }
                public struct Far { let end: Middle.End }
                """
            #expect(Self.held(text, "Outer", for: .sendable) == ["FILE"])
            #expect(Self.held(text, "Far", for: .sendable) == ["stat"])
        }

        @Test func `a type that a reading does not hold stores nothing in it, and one whose protocols it does not hold declares none`() throws {
            var reading = Source.Swift.Conformance.Reading("struct Part { var file: FILE }\npublic struct Whole { let part: Part }", file: "Sources/Kit/Kit.swift")
            let whole = try #require(reading.resolved.first { $0.name == "Whole" })
            #expect(Source.Swift.Conformance.Reading("", file: "Sources/Kit/Kit.swift").held(of: whole, for: .sendable).isEmpty)
            reading.inherited = [:]
            #expect(Self.held(reading, "Whole", for: .sendable) == ["FILE"])
        }

        @Test func `a name is of the C library unless the compiler finds none there, and no answer is read without its sentinel`() {
            let asked = Source.Swift.Conformance.Foreign(asking: ["Int", "pthread_t"])
            #expect(asked.text.hasPrefix("#if canImport(Darwin)\nimport Darwin\ntypealias ForeignAsked0 = Darwin::`Int`\n"))
            func refusal(of name: Swift.String) -> [Source.Swift.Conformance.Diagnostic] {
                asked.lines.filter { $0.value == name }.map { line in
                    .init(file: "/p/Sources/ConformanceProbe/Probe.swift", line: line.key, error: true, message: "'\(name)' is not imported through module 'Glibc'")
                }
            }
            #expect(asked.declared(in: refusal(of: "Int") + refusal(of: "ForeignAbsent")) == ["pthread_t"])
            #expect(asked.declared(in: refusal(of: "Int")) == nil)
            #expect(asked.text.hasSuffix("`ForeignAbsent`\n#endif\n"))
            let line = asked.lines.first { $0.value == "pthread_t" }?.key ?? 0
            let others: [Source.Swift.Conformance.Diagnostic] = [
                .init(file: "/p/Sources/ConformanceProbe/Probe.swift", line: 1, error: true, message: "cannot find type 'A' in scope"),
                .init(file: "/p/Sources/ConformanceProbe/Probe.swift", line: line, error: true, message: "'pthread_t' is deprecated"),
            ]
            #expect(asked.declared(in: others + refusal(of: "ForeignAbsent")) == ["Int", "pthread_t"])
        }
    }
#endif
