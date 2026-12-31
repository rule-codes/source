#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Probe Tests` {
        @Test func `a type in a namespace of a dependency is asked with what its file imports in public`() throws {
            var reading = Source.Swift.Conformance.Reading(
                """
                public import HTTP
                @_exported import struct IETF_RFC_9110.Field
                internal import Byte
                import Kit
                extension HTTP.Client { public struct Whole {} }
                """,
                file: "HTTP.swift"
            )
            reading.merge(.init("import Text\npublic enum Space { public struct A {} }", file: "Space.swift"))
            #expect(reading.outside == ["HTTP", "IETF_RFC_9110", "Kit"])
            let subject = try #require(reading.resolved.first)
            let type = try #require(reading.expression(of: subject, module: "Kit"))
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], outside: reading.outside, questions: [.init(subject: subject, conformance: .sendable, type: type)])
            #expect(
                probe.text.hasPrefix(
                    """
                    import Kit
                    #if canImport(HTTP)
                    import HTTP
                    #endif
                    #if canImport(IETF_RFC_9110)
                    import IETF_RFC_9110
                    #endif

                    func ask
                    """
                )
            )
            #expect(probe.text.contains("ask(sendable: HTTP.Client.Whole.self)"))
        }

        @Test func `a generic parameter bound to a protocol of a dependency is asked inside a function that has the same requirements`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public import HTTP
                extension HTTP {
                    public struct Session<Coder: HTTP.Body.Coder.`Protocol`>: Sendable
                    where Coder: Sendable, Coder.Output: Equatable & Sendable {}
                }
                """,
                file: "HTTP.swift"
            )
            let subject = try #require(reading.resolved.first)
            let type = try #require(reading.expression(of: subject, module: "Kit"))
            #expect(type == "HTTP.Session<Swift.Int>")
            let asked = Source.Swift.Conformance.Question(subject: subject, conformance: .sendable, type: type)
            let question = try #require(reading.generic(asked, module: "Kit"))
            #expect(question.type == "HTTP.Session<Coder>")
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], questions: [question])
            #expect(
                probe.text.hasSuffix(
                    """
                    func probe() {
                        func probeGeneric0<Coder: HTTP.Body.Coder.`Protocol` & Sendable & Swift.Sendable & Swift.Hashable>(_: Coder.Type) where Coder.Output: Equatable & Sendable {
                            ask(sendable: HTTP.Session<Coder>.self)
                        }
                    }

                    """
                )
            )
            let lines = probe.text.split(separator: "\n", omittingEmptySubsequences: false)
            let first = try #require(lines.firstIndex { $0.contains("func probeGeneric0") }) + 1
            #expect(probe.lines == [first: question, first + 1: question, first + 2: question])
        }

        @Test func `a parameter bound to a protocol of the package that no given type meets is asked inside a function too`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public protocol P { associatedtype Q }
                public actor A<B: P> where B.Q == Never {}
                extension A { public enum E { case f } }
                """,
                file: "A.swift"
            )
            let subject = try #require(reading.resolved.first)
            let type = try #require(reading.expression(of: subject, module: "Kit"))
            let question = try #require(reading.generic(.init(subject: subject, conformance: .sendable, type: type), module: "Kit"))
            #expect(question.type == "Kit::A<B>.E")
            #expect(question.generics?.parameters == ["B: P & Swift.Sendable & Swift.Hashable"])
            #expect(question.generics?.constraints == ["B.Q == Never"])
        }

        @Test func `a type in an extension of a dependency's generic type is asked inside a function with the extension's requirements`() throws {
            var reading = Source.Swift.Conformance.Reading(
                """
                public import Either
                public protocol P { associatedtype Q }
                public struct Given: P { public typealias Q = Int }
                extension Either where Left: P & ~Copyable, Right: P, Left.Q == Right.Q, Left.Q: ~Copyable {
                    public struct Coder<Upstream: P>: ~Copyable where Upstream.Q: ~Copyable, Upstream.Q == Left.Q {}
                }
                """,
                file: "A.swift"
            )
            let subject = try #require(reading.resolved.last)
            reading.borrow(from: reading, libraries: [(reading, "Kit")])
            let asked = Source.Swift.Conformance.Question(subject: subject, conformance: .sendable, type: "Either.Coder")
            #expect(reading.generic(asked, module: "Kit") == nil)
            #expect(reading.unshaped(subject) == ["Either"])
            let beneath = Source.Swift.Conformance.Reading("public enum Either<Left: ~Copyable, Right: ~Copyable>: ~Copyable {}", file: "Either.swift")
            reading.borrow(["Either"], beneath: [beneath])
            let question = try #require(reading.generic(asked, module: "Kit"))
            #expect(question.type == "Either<Left, Right>.Coder<Upstream>")
            #expect(
                question.generics?.parameters == [
                    "Left: Swift.Sendable & Swift.Hashable", "Right: Swift.Sendable & Swift.Hashable", "Upstream: P & Swift.Sendable & Swift.Hashable",
                ]
            )
            #expect(question.generics?.constraints == ["Upstream.Q == Left.Q", "Left: P", "Right: P", "Left.Q == Right.Q"])
        }

        @Test func `a requirement of a dependency's type names its neighbour by the neighbour's path`() throws {
            var reading = Source.Swift.Conformance.Reading("extension Space.Box { public struct A {} }", file: "A.swift")
            let subject = try #require(reading.resolved.first)
            let beneath = Source.Swift.Conformance.Reading(
                "public enum Space {}\nextension Space { public protocol Symbol {}\n public struct Box<T: Symbol & Swift.Sendable> {} }",
                file: "Space.swift"
            )
            reading.borrow(["Space", "Space.Box"], beneath: [beneath])
            let question = try #require(reading.generic(.init(subject: subject, conformance: .sendable, type: "A"), module: "Kit"))
            #expect(question.generics?.parameters == ["T: Space.Symbol & Swift.Sendable & Swift.Sendable & Swift.Hashable"])
        }

        @Test func `a name two dependencies declare differently is not borrowed`() throws {
            var reading = Source.Swift.Conformance.Reading("extension Box { public struct A {} }", file: "A.swift")
            let subject = try #require(reading.resolved.first)
            let sources = ["public struct Box<T> {}", "public struct Box {}"].map { Source.Swift.Conformance.Reading($0, file: "Box.swift") }
            reading.borrow(["Box"], beneath: sources)
            #expect(reading.unshaped(subject) == ["Box"])
        }

        @Test func `a type without a generic parameter is not asked again`() throws {
            let reading = Source.Swift.Conformance.Reading("public struct A {}", file: "A.swift")
            let subject = try #require(reading.resolved.first)
            #expect(reading.generic(.init(subject: subject, conformance: .sendable, type: "A"), module: "Kit") == nil)
        }

        @Test func `the probe is one file that asks every question of the compiler`() throws {
            let subjects = Source.Swift.Conformance.Reading("public struct A {}\n#if os(Linux)\npublic struct B {}\n#endif", file: "A.swift").resolved
            let (plain, hosted) = (try #require(subjects.first), try #require(subjects.last))
            let questions = [
                Source.Swift.Conformance.Question(subject: plain, conformance: .sendable, type: "Kit::A"), .init(subject: hosted, conformance: .equatable, type: "Kit::B"),
                .init(subject: hosted, conformance: .hashable, type: "Kit::B.`Protocol`<A.B>"), .init(subject: plain, conformance: .hashable, type: "Kit::Protocol<A>.B"),
            ]
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit", "Deque"], questions: questions)
            #expect(
                probe.text == """
                    import Deque
                    import Kit

                    func ask<T: Swift.Sendable & ~Swift.Copyable & ~Swift.Escapable>(sendable: T.Type) {}
                    func ask<T: Swift.Equatable & ~Swift.Copyable & ~Swift.Escapable>(equatable: T.Type) {}
                    func ask<T: Swift.Hashable & ~Swift.Copyable & ~Swift.Escapable>(hashable: T.Type) {}

                    final class ProbeObject: Swift.Sendable, Swift.Hashable {
                        static func == (lhs: ProbeObject, rhs: ProbeObject) -> Swift.Bool { lhs === rhs }
                        func hash(into hasher: inout Swift.Hasher) {}
                    }

                    func probe() {
                        ask(sendable: Kit::A.self)
                        #if (os(Linux))
                        ask(equatable: Kit::B.self)
                        #else
                        #warning("absent on this platform")
                        #endif
                        #if (os(Linux))
                        typealias ProbeAsked2 = Kit::B.`Protocol`<A.B>
                        ask(hashable: ProbeAsked2.self)
                        #else
                        #warning("absent on this platform")
                        #endif
                        ask(hashable: Kit::Protocol<A>.B.self)
                    }

                    """
            )
            #expect(probe.lines == [14: questions[0], 16: questions[1], 18: questions[1], 21: questions[2], 22: questions[2], 24: questions[2], 26: questions[3]])
        }
    }
#endif
