#if SwiftSyntax
    internal import Path
    import Source
    import Source_Identity
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Reading Tests` {
        static func read(_ text: Swift.String) -> Source.Swift.Conformance.Reading { .init(text, file: "Sources/Kit/Kit.swift") }

        static func types(_ text: Swift.String, module: Swift.String = "Kit") -> [Swift.String?] {
            let reading = read(text)
            return reading.resolved.map { reading.expression(of: $0, module: module) }
        }

        @Test func `a generic type of the standard library around a type is given a number for each parameter`() {
            let names = [
                "Array", "ArraySlice", "ContiguousArray", "Set", "Optional", "CollectionOfOne", "EmptyCollection", "Range", "ClosedRange",
            ]
            for name in names { #expect(Self.types("extension Swift.\(name) { public struct A {} }") == ["Swift.\(name)<Swift.Int>.A"], "\(name)") }
            #expect(Self.types("extension Swift.Dictionary { public struct A {} }") == ["Swift.Dictionary<Swift.Int, Swift.Int>.A"])
            #expect(Self.types("extension Swift.Int { public struct A {} }") == ["Swift.Int.A"])
            #expect(Self.types("extension Array<Byte> { public struct A {} }") == ["Array<Byte>.A"])
            #expect(Self.types("public class B<C, D> {}\nextension B { public struct A {} }") == ["Kit::B<Swift.Int, Swift.Int>.A"])
        }

        @Test func `each requirement of the standard library is met by a type that has it`() {
            let given = [
                "Error": "Swift.Never", "BinaryFloatingPoint": "Swift.Double", "FloatingPoint": "Swift.Double", "StringProtocol": "Swift.String",
                "UnsignedInteger": "Swift.UInt", "Sequence": "Swift.Array<Swift.Int>", "Collection": "Swift.Array<Swift.Int>",
                "BidirectionalCollection": "Swift.Array<Swift.Int>", "RandomAccessCollection": "Swift.Array<Swift.Int>",
                "MutableCollection": "Swift.Array<Swift.Int>", "RangeReplaceableCollection": "Swift.Array<Swift.Int>", "Clock": "Swift.ContinuousClock",
                "InstantProtocol": "Swift.ContinuousClock.Instant", "Hashable": "Swift.Int", "Hashable & Swift.StringProtocol": "Swift.String",
            ]
            for (required, type) in given { #expect(Self.read("").argument(meeting: required) == type, "\(required)") }
        }

        @Test func `a class is given by its name or the end of it, the first in order, and any other object by the probe's`() {
            let reading = Self.read("public enum B { public final class Base {} }\npublic enum A { public final class Base {} }\npublic class Top {}")
            #expect(reading.argument(meeting: "Top") == "Top")
            #expect(reading.argument(meeting: "Base") == "A.Base")
            #expect(reading.argument(meeting: "B.Base") == "B.Base")
            #expect(reading.argument(meeting: "AnyObject & Sendable") == "ProbeObject")
        }

        @Test func `a type is bound to a class where a parameter on its path is`() {
            let reading = Self.read(
                """
                public class Base {}
                public struct A<B: AnyObject> { public struct C {} }
                public struct D<E: Hashable & Base> {}
                extension Array { public struct F {} }
                """
            )
            #expect(reading.resolved.map(\.name) == ["A", "A.C", "D", "Array.F"])
            #expect(reading.resolved.map(reading.classed) == [true, true, true, false])
        }

        @Test func `a type of the module's own name needs no selector`() {
            #expect(Self.types("public struct Kit { public struct A {} }\npublic struct B {}") == ["Kit", "Kit.A", "Kit::B"])
        }

        @Test func `two files are read as one, and the first of two namesakes stays`() {
            var first = Self.read("import X\npublic struct A<B: Hashable> { let c: D; func e() { CPU.Secret.mark(c) } }\npublic class F {}\nclass R {}\nprotocol G {}")
            let second = Self.read(
                """
                import Y
                public struct H {}
                extension A: I { static func == (j: Self, k: Self) -> Bool { true }; func l() { CPU.Secret.mark(m) } }
                struct A { let m: N }
                class F<O> {}
                class P {}
                class R {}
                protocol Q {}
                """
            )
            first.merge(second)
            #expect(first.subjects.map(\.name) == ["A", "H"])
            #expect(first.shapes == ["A": ["B"], "F": [], "H": [], "P": [], "R": []])
            #expect(first.requirements == ["A": ["Hashable"], "F": [], "H": [], "P": [], "R": []])
            #expect(first.constraints == ["A": [], "F": [], "H": [], "P": [], "R": []])
            #expect(first.modules == ["Sources/Kit/Kit.swift": ["X", "Y"]])
            #expect(first.classes == ["F": "F", "P": "P", "R": "R"])
            #expect(first.stored.map(\.owner) == ["A", "H", "A"])
            #expect(first.marked == ["A": ["c", "m"]])
            #expect(first.equated == ["A"])
            #expect(first.protocols == ["G", "Q"])
            #expect(first.extensions.map(\.type) == ["A"])
            #expect(first.resolved.map(\.secret) == ["c", nil])
            #expect(first.resolved.first?.declared == ["I"])
        }

        @Test func `a type of a module that its file does not import brings no module, and an actor in a type is known by its path`() {
            #expect(Self.read("extension HTTP { public struct Whole {} }").outside.isEmpty)
            #expect(Self.read("public struct A { actor B<C> {} }").shapes == ["A": [], "A.B": ["C"]])
        }

        @Test func `a parameter is asked with its own protocol until a type is known that conforms to it`() throws {
            var reading = Self.read("protocol P {}\npublic struct A<B: P> {}")
            let subject = try #require(reading.resolved.first)
            let question = Source.Swift.Conformance.Question(subject: subject, conformance: .sendable, type: "A")
            #expect(reading.generic(question, module: "Kit")?.generics?.parameters == ["B: P & Swift.Sendable & Swift.Hashable"])
            reading.conformers = [.init(type: "C", protocols: ["Q"])]
            #expect(reading.generic(question, module: "Kit")?.type == "Kit::A<B>")
            reading.conformers = [.init(type: "C", protocols: ["P", "Q"])]
            #expect(reading.generic(question, module: "Kit") == nil)
            #expect(reading.generic(question, module: "Kit", after: "type 'C' does not conform to protocol 'Q'") == nil)
            #expect(reading.generic(question, module: "Kit", after: "type 'Int' does not conform to protocol 'P'")?.type == "Kit::A<B>")
            #expect(reading.generic(question, module: "Kit", after: "requires the types 'C.Output' and 'C.Input' be equivalent")?.type == "Kit::A<B>")
            #expect(reading.expression(of: subject, module: "Kit") == "Kit::A<C>")
        }

        @Test func `a value parameter is asked with one`() throws {
            let reading = Self.read("public struct A<B, let count: Int> {}")
            let question = Source.Swift.Conformance.Question(subject: try #require(reading.resolved.first), conformance: .sendable, type: "A")
            #expect(reading.generic(question, module: "Kit")?.type == "Kit::A<B, 1>")
        }

        @Test func `a value parameter is asked with the number that the type, or one around it, exists for`() throws {
            let text = """
                public final class A<let n: Int, B> {}
                extension A where n == 2, B: P { public struct C {} }
                extension A.C { public struct D {} }
                extension A where -3 == n { public enum E { case f } }
                public struct G<let n: Int> where n == 4 {}
                public struct H<let n: Int, let m: Int> where n == m {}
                """
            let reading = Self.read(text)
            let types = ["A<2, Swift.Int>.C", "A<2, Swift.Int>.C.D", "A<-3, Swift.Int>.E", "G<4>", "H<1, 1>"]
            #expect(Self.types(text) == types.map { "Kit::\($0)" })
            let questions = reading.resolved.map { reading.generic(.init(subject: $0, conformance: .sendable, type: ""), module: "Kit") }
            #expect(questions.map { $0?.type } == ["Kit::A<2, B>.C", "Kit::A<2, B>.C.D", "Kit::A<-3, B>.E", nil, nil])
            #expect(questions.map { $0?.generics?.constraints } == [["B: P"], ["B: P"], [], nil, nil])
        }

        @Test func `a type whose requirements are not known is given numbers, and asked with what every question needs`() throws {
            var reading = Self.read("public struct A<B: Error, C> where B: Equatable, C == Int {}")
            reading.requirements = [:]
            reading.constraints = [:]
            let subject = try #require(reading.resolved.first)
            #expect(reading.expression(of: subject, module: "Kit") == "Kit::A<Swift.Int, Swift.Int>")
            let question = try #require(reading.generic(.init(subject: subject, conformance: .sendable, type: "A"), module: "Kit"))
            #expect(question.generics == .init(parameters: ["B: Swift.Sendable & Swift.Hashable", "C: Swift.Sendable & Swift.Hashable"], constraints: []))
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], questions: [question])
            #expect(probe.text.contains("<B: Swift.Sendable & Swift.Hashable, C: Swift.Sendable & Swift.Hashable>(_: B.Type, _: C.Type) {"))
        }

        @Test func `a Sendable written on two extensions is written once more each`() {
            let resolved = Self.read("public struct A {}\nextension A: Sendable {}\nextension A: Hashable, Sendable {}\nextension B: Sendable {}").resolved
            #expect(resolved.map(\.written) == [["extension A : Sendable", "extension A : Hashable , Sendable"]])
            #expect(resolved.first?.identity.name == "Sources/Kit/Kit.swift A declared Sendable")
        }

        @Test func `what another target gives is borrowed, and one's own shape is kept`() {
            let whole = Self.read("public struct A<B: Error> {}\npublic struct C<D: Error> {}\nstruct Array<E> {}\nprotocol F {}")
            var own = Self.read("public struct C<D: Hashable, G> {}\nextension A { public struct H {} }")
            own.borrow(from: whole, libraries: [])
            #expect(own.borrowed == ["A": ["B"]])
            #expect(own.requirements["C"] == ["Hashable", ""])
            #expect(own.protocols == ["F"])
            #expect(own.conformers.isEmpty)
            #expect(own.resolved.map { own.expression(of: $0, module: "Kit") } == ["Kit::C<Swift.Int, Swift.Int>", "A<Swift.Never>.H"])
            var packed = Self.read("extension A { public struct H {} }")
            packed.borrow(from: Self.read("public struct A<each B> {}"), libraries: [])
            #expect(packed.resolved.map { packed.expression(of: $0, module: "Kit") } == [nil])
            #expect(packed.resolved.map { packed.parameters(of: $0) } == [nil])
        }

        @Test func `the types given for a protocol are those without parameters or clause, the most asked about first`() {
            let library = Self.read(
                """
                public protocol P {}
                public struct Two: P, Hashable, Sendable {}
                public struct One: P, Sendable {}
                public struct Also {}
                extension Also: P {}
                extension Also: Sendable {}
                public struct Generic<A>: P {}
                public struct None: Hashable {}
                #if Trait
                    public struct Traited: P {}
                #endif
                #if os(Linux)
                    public struct Hosted: P {}
                #endif
                """
            )
            var reading = Self.read("public struct Box<A: P> {}\npublic struct Both<A: P & Q> {}\nprotocol Q {}")
            reading.borrow(from: library, libraries: [(library, "Library")])
            #expect(reading.conformers.map(\.type) == ["Library::Two", "Library::Also", "Library::One"])
            #expect(reading.expression(of: reading.resolved[0], module: "Kit") == "Kit::Box<Library::Two>")
        }

        @Test func `a name is split at its points, not at those in backticks`() throws {
            let subject = try #require(Self.read("extension A.`B.C D` . E { public struct F {} }").resolved.first)
            #expect(subject.key == "A.B.C D.E.F")
            #expect(Self.types("extension A.`B.C D` . E { public struct F {} }") == ["A.`B.C D`.E.F"])
        }

        @Test func `a key drops each module selector with its module, and Swift in front`() {
            #expect(Source.Swift.Conformance.key("Kit::A<Other_1::B>") == "A<B>")
            #expect(Source.Swift.Conformance.key("::A") == "A")
            #expect(Source.Swift.Conformance.key("Swift::Swift.Swift.Int") == "Int")
            #expect(Source.Swift.Conformance.key("Swiftly.Int") == "Swiftly.Int")
            #expect(Source.Swift.Conformance.key("").isEmpty)
        }

        @Test func `the simple name of a type is the last of its path`() throws {
            #expect(Self.read("extension A.B { public struct C {} }").subjects.map(\.simple) == ["C"])
            #expect(Self.read("public struct A {}").subjects.map(\.simple) == ["A"])
        }
    }
#endif
