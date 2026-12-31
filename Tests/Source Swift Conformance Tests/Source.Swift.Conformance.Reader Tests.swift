#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Reader Tests` {
        static func read(_ text: Swift.String) -> Source.Swift.Conformance.Reading { .init(text, file: "Sources/Kit/Kit.swift") }

        static func names(_ text: Swift.String) -> [Swift.String] { read(text).subjects.map(\.name) }

        @Test func `an extension inside a type, which the compiler refuses, ends no type`() {
            #expect(Self.names("public struct A { extension B { public struct C {} }; public struct D {} }\npublic struct E {}") == ["A", "A.D", "E"])
        }

        @Test func `a condition that joins a trait to a platform is asked under the platform alone`() {
            let text = """
                #if Kernel && os(Windows)
                    public struct A {}
                #endif
                #if Kernel
                    public struct B {}
                #elseif os(Windows)
                    public struct C {}
                #endif
                #if !Kernel
                    public struct D {}
                #endif
                """
            let subjects = Source.Swift.Conformance.Reading(text, file: "Sources/Kit/Kit.swift", traits: ["Kernel"]).subjects
            #expect(subjects.map(\.name) == ["A", "B", "C", "D"])
            #expect(subjects.map(\.condition) == ["(true && os(Windows))", nil, "!(true) && (os(Windows))", "(!true)"])
        }

        @Test func `only what outside code can name is a subject`() {
            let text = """
                public struct A { public struct _B {}; struct C { public struct D {} }; fileprivate struct E {}; public enum F { case g } }
                @_spi(Kit) public struct H {}
                @available(*, deprecated) public struct I {}
                @available(*, unavailable) public struct J {}
                @available(macOS, obsoleted: 27) public struct K {}
                @available(macOS 27, *) public struct L {}
                @available public struct M {}
                #if A
                    @inlinable public struct N {}
                #endif
                public(set) struct O {}
                #if B
                    @frozen
                #endif
                public struct P {}
                """
            #expect(Self.names(text) == ["A", "A.F", "L", "M", "N", "P"])
        }

        @Test func `a type in an extension has the extension's access unless it says its own`() {
            let text = """
                public extension A { struct B {}; internal struct C {}; struct D { struct E {} } }
                extension A { struct F {}; public struct G {} }
                private extension A { public struct H {} }
                @available(*, unavailable) extension A { public struct I {} }
                @available(*, unavailable) public extension A { struct J {} }
                """
            #expect(Self.names(text) == ["A.B", "A.D", "A.G"])
        }

        @Test func `an enum without a case holds no value, also where a clause could give one`() {
            let text = """
                public enum A {}
                public enum B { static let c = 1; func d() {} }
                public enum E {
                    #if F
                        case g
                    #endif
                }
                public enum H {
                    #if F
                        static let i = 1
                    #else
                    #endif
                }
                public struct J {}
                """
            #expect(Self.read(text).subjects.filter(\.inhabited).map(\.name) == ["E", "J"])
        }

        @Test func `a class is remembered with its parameters, and only one without parameters can be given`() {
            let reading = Self.read("public class A {}\nfinal class B<C> {}\npublic enum D { public final class E {} }\nactor F { struct G {} }\nmacro h() = #i\nfunc j() { struct K {} }")
            #expect(reading.classes == ["A": "A", "D.E": "D.E"])
            #expect(reading.shapes == ["A": [], "B": ["C"], "D": [], "D.E": [], "F": []])
        }

        @Test(arguments: ["actor", "final class"])
        func `a type nested in a generic actor or class from another file is given what its requirements ask`(kind: Swift.String) throws {
            var reading = Self.read("public \(kind) A<B: Hashable, C> where C: Error, C.D == Never {}")
            reading.merge(Self.read("extension A { public enum E { case f } }"))
            let subject = try #require(reading.resolved.first)
            let type = try #require(reading.expression(of: subject, module: "Kit"))
            #expect(type == "Kit::A<Swift.Int, Swift.Never>.E")
            let question = try #require(reading.generic(.init(subject: subject, conformance: .sendable, type: type), module: "Kit"))
            #expect(question.type == "Kit::A<B, C>.E")
            #expect(question.generics?.parameters == ["B: Hashable & Swift.Sendable & Swift.Hashable", "C: Error & Swift.Sendable & Swift.Hashable"])
            #expect(question.generics?.constraints == ["C.D == Never"])
        }

        @Test func `a value parameter is given a value, and a pack has no type to give`() {
            let reading = Self.read("public struct A<let b: Int> { public struct H {} }\npublic struct C<each D> {}\npublic struct E<F, G: Hashable> where F: Error, F: Sendable, G == Int {}")
            #expect(reading.shapes == ["A": ["let b"], "A.H": [], "C": nil as [Swift.String]?, "E": ["F", "G"]])
            #expect(reading.requirements["E"] == [" & Error & Sendable", "Hashable"])
            #expect(reading.subjects.map { reading.expression(of: $0, module: "Kit") } == ["Kit::A<1>", "Kit::A<1>.H", nil, "Kit::E<Swift.Never, Swift.Int>"])
            #expect(reading.subjects.map { reading.parameters(of: $0) } == [[], [], nil, ["F", "G"]] as [[Swift.String]?])
        }

        @Test func `a protocol is remembered by its whole name, and what an equality is written for too`() {
            let reading = Self.read("protocol A {}\npublic enum B { protocol C {}; static func == (d: Self, e: Self) -> Bool { true } }\nfunc == (f: B, g: B) -> Bool { true }")
            #expect(reading.protocols == ["A", "B.C"])
            #expect(reading.equated == ["B"])
            #expect(!reading.importsSyntax)
            #expect(Self.read("import SwiftSyntax").importsSyntax)
            #expect(!Self.read("import SwiftSyntaxBuilder").importsSyntax)
        }

        @Test func `what a value stores is read, and what it computes, shares or makes later is not`() {
            let text = """
                struct A {
                    let a: B, b: [C.D<E>]
                    var c: F { didSet { g() } }
                    var h: I { willSet { g() } didSet { g() } }
                    var j: K { l }
                    var m: N { get { l } set { g() } }
                    static let o: P = q
                    lazy var r: S = q
                    let t = q
                    let u: (V) -> W, x: any Y, z: X.Type, w: some Z, v: @Sendable T
                    #if G
                        let y: H
                    #endif
                }
                enum J { case a(K), b(l: M, N), c }
                """
            let stored = Self.read(text).stored
            #expect(stored.map(\.owner) == ["A", "J"])
            #expect(stored.map(\.names) == [["a", "b", "c", "h", "t", "u", "x", "z", "w", "v", "y"], []])
            #expect(stored.map(\.types) == [["B", "C.D<E>", "E", "F", "I", "T", "H"], ["K", "M", "N"]])
        }

        @Test func `the clauses around a type say when it is there`() {
            let text = """
                #if os(macOS)
                    public struct A {}
                #elseif os(Linux) && Trait
                    public struct B {}
                #elseif os(Windows)
                    public struct C {}
                #else
                    public struct D {}
                #endif
                #if !hasFeature(Embedded)
                    public struct E {}
                #else
                    public struct F {}
                #endif
                #if hasFeature(Embedded)
                    public struct G {}
                #else
                    public struct H {}
                #endif
                """
            let subjects = Self.read(text).subjects
            #expect(subjects.map(\.name) == ["A", "B", "C", "D", "E", "H"])
            #expect(
                subjects.map(\.condition) == ["(os(macOS))", "!(os(macOS))", "!(os(macOS)) && (os(Windows))", "!(os(macOS)) && !(os(Windows))", nil, nil]
            )
            #expect(subjects.map(\.clause) == [0, 1, 2, 3, 4, 7])
        }

        @Test func `a protocol list is read without the module, the ownership and the attribute`() throws {
            let subject = try #require(Self.read("public struct A: B & Swift.Sendable, ~Copyable, @unchecked C, Kit::D {}").subjects.first)
            #expect(subject.declared == ["B", "Sendable", "C", "D"])
            #expect(subject.sendableWritten)
            #expect(try #require(Self.read("public struct A: @unchecked Sendable {}").subjects.first).sendableWritten == false)
        }

        @Test func `a secret is what is marked by name, through self, a span or an assignment`() {
            func secrets(_ body: Swift.String) -> [Swift.String?] {
                Self.read("public struct A { let a: B; let b: B; var span: B\n    \(body)\n}").resolved.map(\.secret)
            }
            #expect(secrets("func c() { CPU.Secret.mark(a) }") == ["a"])
            #expect(secrets("var c: B { CPU.Secret.mark(self.b.mutableSpan) }") == ["b"])
            #expect(secrets("subscript(c: Int) -> B { CPU.Secret.mark(self.span) }") == ["span"])
            #expect(secrets("init() { self.b = CPU.Secret.mark(c) + 1 }") == ["b"])
            #expect(secrets("init() { let d = CPU.Secret.mark(c()) }") == [nil])
            #expect(secrets("init() { d + CPU.Secret.mark(1) }") == [nil])
            #expect(secrets("func c() { CPU.Secret.show(a) }") == [nil])
            #expect(secrets("func c() { CPU.Secret.mark(b); CPU.Secret.mark(a) }") == ["a"])
            #expect(Self.read("func c() { CPU.Secret.mark(a) }").marked.isEmpty)
        }
    }
#endif
