#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Standard_Library_Extensions_Test_Support
    import Testing

    @Suite struct `Source.Swift.Conformance.Change Tests` {
        static let text = "public struct A: Hashable, Sendable {}\n#if B\n    public struct C {}\n#endif\n"

        static func change(_ index: Swift.Int, _ name: Source.Swift.Conformance.Name, removal: Swift.Bool = false) throws -> Source.Swift.Conformance.Change {
            let subject = try #require(Source.Swift.Conformance.Reading(text, file: "A.swift").resolved.dropFirst(index).first)
            return removal ? .removal(.init(subject: subject, conformance: name, type: "Kit::A")) : .addition(.init(subject: subject, conformance: name, parameters: []))
        }

        @Test func `a change says of which type it changes which conformance, and how`() throws {
            let (removal, addition) = (try Self.change(0, .sendable, removal: true), try Self.change(1, .hashable))
            #expect([removal, addition].map(\.subject.name) == ["A", "C"])
            #expect([removal, addition].map(\.conformance) == [.sendable, .hashable])
            #expect([removal, addition].map(\.spelled) == ["removed", "added"])
        }

        @Test func `a file is given what is taken and what is added at once`() throws {
            let changes = [try Self.change(0, .sendable, removal: true), try Self.change(1, .hashable), try Self.change(1, .sendable)]
            #expect(
                Source.Swift.Conformance.Change.text(Self.text, file: "A.swift", applying: changes) == """
                    public struct A: Hashable {}
                    #if B
                        public struct C {}

                        extension C: Swift.Hashable {}
                        extension C: Swift.Sendable {}
                    #endif

                    """
            )
            #expect(Source.Swift.Conformance.Change.text(Self.text, file: "A.swift", applying: []) == Self.text)
        }

        @Test func `an addition to a file that is not finished stands in the open clause, and one to no file changes nothing`() throws {
            let text = "#if B\n    public struct C {}\n"
            let subject = try #require(Source.Swift.Conformance.Reading(text, file: "A.swift").resolved.first)
            let added = Source.Swift.Conformance.Addition.appended([.init(subject: subject, conformance: .equatable, parameters: [])], to: text)
            #expect(added.text == "#if B\n\nextension C: Swift.Equatable {}\n    public struct C {}\n")
            let none = Source.Swift.Conformance.Addition.appended([], to: text)
            #expect(none.text == text)
            #expect(none.lines.isEmpty)
        }

        @Test(.hang)
        func `no change needs no proof, and the same change twice is refused once`() async throws {
            let none = await Source.Swift.Conformance.settled([Source.Swift.Conformance.Change]()) { _ async -> String? in "never asked" }
            #expect(none.kept.isEmpty)
            #expect(none.refused.isEmpty)
            let change = try Self.change(0, .equatable)
            var tried = 0
            let twice = await Source.Swift.Conformance.settled([change, change]) { _ async -> String? in
                tried += 1
                return "\(tried)"
            }
            #expect(twice.kept.isEmpty)
            #expect(twice.refused == [change: "2"])
        }
    }
#endif
