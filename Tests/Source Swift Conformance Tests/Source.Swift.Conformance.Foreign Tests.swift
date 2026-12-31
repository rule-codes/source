#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Foreign Tests` {
        static func held(_ text: Swift.String, _ type: Swift.String, for conformance: Source.Swift.Conformance.Name) -> Swift.Set<Swift.String> {
            let reading = Source.Swift.Conformance.Reading(text, file: "Sources/Kit/Kit.swift")
            return Swift.Set(reading.resolved.filter { $0.name == type }.flatMap { reading.held(of: $0, for: conformance) }.map(\.name))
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
        }
    }
#endif
