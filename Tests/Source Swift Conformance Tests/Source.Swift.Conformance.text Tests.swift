#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.text Tests` {
        static func removed(_ text: Swift.String, _ keys: Swift.Set<Swift.String>, emptied: Source.Swift.Conformance.Emptied = .removed) -> Swift.String {
            Source.Swift.Conformance.text(removingSendableFrom: text, keys: keys, emptied: emptied)
        }

        @Test(arguments: [
            ("struct B: Hashable, Sendable, Sendable {}", "struct B: Hashable {}"), ("struct B: Sendable, Swift.Sendable {}", "struct B {}"),
            ("struct B: Sendable, Hashable, Sendable {}", "struct B: Hashable {}"), ("struct B: Hashable, Sendable, Codable {}", "struct B: Hashable, Codable {}"),
            ("struct B: Hashable, Sendable where C: Sendable {}", "struct B: Hashable where C: Sendable {}"), ("enum B: Hashable {}", "enum B: Hashable {}"),
            ("struct B: Hashable, @unchecked Sendable {}", "struct B: Hashable, @unchecked Sendable {}"), ("struct B {}", "struct B {}"),
        ])
        func `Sendable is taken out wherever it stands, also twice`(text: Swift.String, left: Swift.String) {
            #expect(Self.removed(text, ["B"]) == left)
        }

        @Test func `a nested type is found by its whole name, and one in a class, an actor, a protocol or a function is not`() {
            let text = """
                enum A: Sendable { struct B: Sendable {}; enum C: Sendable {} }
                extension A { struct D: Sendable {} }
                class E { struct B: Sendable {} }
                actor F { struct B: Sendable {} }
                protocol G { struct B: Sendable {} }
                func h() { struct B: Sendable {} }
                struct I: Sendable {}
                """
            #expect(
                Self.removed(text, ["A.B", "A.C", "A.D", "B", "E.B", "F.B", "G.B", "I"]) == """
                    enum A: Sendable { struct B {}; enum C {} }
                    extension A { struct D {} }
                    class E { struct B: Sendable {} }
                    actor F { struct B: Sendable {} }
                    protocol G { struct B: Sendable {} }
                    func h() { struct B: Sendable {} }
                    struct I {}
                    """
            )
        }

        @Test(arguments: [
            ("extension B: Sendable {}", ""), ("extension B: Sendable {}\n", ""), ("a()\nextension B: Sendable {}\nc()\n", "a()\nc()\n"),
            ("a()\n\nextension B: Sendable {}\n\nc()\n", "a()\n\nc()\n"), ("a()\n\nextension B: Sendable {}", "a()\n"), ("a()\n\n  extension B: Sendable {} \t\r\n", "a()\n"),
            ("a()\n\nextension B: Sendable {}\nc()\n", "a()\n\nc()\n"), ("\nextension B: Sendable {}\n\nc()\n", "\n\nc()\n"),
        ])
        func `an extension left without a conformance goes with its line, and with the blank line that stood on both sides`(text: Swift.String, left: Swift.String) {
            #expect(Self.removed(text, ["B"]) == left)
        }

        @Test(arguments: [
            ("a(); extension B: Sendable {}\n", "a(); extension B {}\n"), ("extension B: Sendable {} // why\n", "extension B {} // why\n"),
            ("extension B: Sendable { func a() {} }", "extension B { func a() {} }"), ("extension B: Hashable, Sendable {}", "extension B: Hashable {}"),
            ("public extension B: Sendable {}", "public extension B {}"), ("@available(*, unavailable) extension B: Sendable {}", "@available(*, unavailable) extension B {}"),
            ("extension B: Sendable where C: Sendable {}", "extension B: Sendable where C: Sendable {}"),
        ])
        func `an extension that holds or says more, or shares its line, stays`(text: Swift.String, left: Swift.String) {
            #expect(Self.removed(text, ["B"]) == left)
        }

        @Test func `an extension stays where its line is not asked to go`() {
            #expect(Self.removed("extension B: Sendable {}\n", ["B"], emptied: .kept) == "extension B {}\n")
        }
    }
#endif
