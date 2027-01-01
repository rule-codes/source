#if SwiftSyntax
    import Source
    import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite
    struct `Source.Swift.Conformance.needed Tests` {
        static let subjects = Source.Swift.Conformance.Reading(
            """
            public enum Kit {
                public struct Plain: Sendable { let a: Int }
                public struct Coded: Sendable, Hashable { let a: Int }
                @Made public struct Made: Sendable { let a: Int }
                @Made public struct Both: Sendable, Hashable { let a: Int }
                @frozen public struct Frozen: Sendable { let a: Int }
                @MainActor public struct Shown: Sendable { let a: Int }
                public struct Failure: Sendable, Error { let a: Int }
            }
            """,
            file: "Sources/Kit/Kit.swift"
        ).resolved

        static func needed(_ messages: Swift.String...) -> Swift.Set<Swift.String> {
            let output = messages.map { "/kit/Sources/Kit/Kit.swift:1:1: error: \($0)\n" }.joined()
            return Source.Swift.Conformance.needed(Source.Swift.Conformance.Diagnostic.all(in: output), among: subjects)
        }

        @Test
        func `the attributes of a type are read`() {
            #expect(Self.subjects.first { $0.name == "Kit.Both" }?.attributes == ["Made"])
            #expect(Self.subjects.first { $0.name == "Kit.Plain" }?.attributes == [])
        }

        @Test
        func `a type called not Sendable shows that each with no other attribute or protocol needs its own`() {
            #expect(Self.needed("stored property 'a' of 'Sendable'-conforming struct 'Held' has non-Sendable type 'Kit.Plain'") == ["Kit.Plain"])
            #expect(
                Self.needed("static property 'a' is not concurrency-safe because non-'Sendable' type 'Kit.Both' may have shared mutable state")
                    == ["Kit.Plain", "Kit.Coded", "Kit.Made", "Kit.Both"]
            )
            #expect(
                Self.needed("type 'Kit.Coded' does not conform to the 'Sendable' protocol", "capture of 'a' with non-Sendable type 'Kit.Made' in a '@Sendable' closure")
                    == ["Kit.Plain", "Kit.Coded", "Kit.Made", "Kit.Both"]
            )
        }

        @Test
        func `a frozen type, a collection, another type and another error show nothing`() {
            #expect(Self.needed("stored property 'a' of 'Sendable'-conforming struct 'Held' has non-Sendable type 'Kit.Frozen'").isEmpty)
            #expect(Self.needed("stored property 'a' of 'Sendable'-conforming struct 'Held' has non-Sendable type '[Kit.Plain]'").isEmpty)
            #expect(Self.needed("stored property 'a' of 'Sendable'-conforming struct 'Held' has non-Sendable type 'Other.Plain'").isEmpty)
            #expect(Self.needed("type 'Kit.Plain' does not conform to protocol 'Hashable'", "cannot find 'a' in scope").isEmpty)
        }
    }
#endif
