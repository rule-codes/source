#if SwiftSyntax
    internal import Path
    import Source
    import Source_Identity
    internal import Source_Swift
    import Source_Swift_Conformance
    import Standard_Library_Extensions_Test_Support
    import Testing

    @Suite
    struct `Source.Swift.Conformance Tests` {
        static let source = """
            public struct Plain {
                public var x: Int
            }

            @frozen public struct Frozen: Sendable, Hashable {
                public var x: Int
            }

            @frozen public enum Either<Left, Right> {
                case left(Left)
                case right(Right)
            }

            extension Either: Sendable where Left: Sendable, Right: Sendable {}

            public enum Namespace {
                public struct Inner {}
                struct Hidden {}
            }

            public struct Boxed: Swift.Sendable, Equatable {}

            extension Plain: Swift.Equatable {}

            public extension Swift.String {
                struct Leading {}
            }

            #if canImport(SwiftUI)
                public struct Shown {}
            #endif

            #if hasFeature(Embedded)
                public struct Embedded {}
            #endif

            struct Internal {}
            """

        static let reading = Source.Swift.Conformance.Reading(source, file: "Sources/Kit/Kit.swift")

        @Test
        func `public structs and enums with a value are read, namespaces and internal types are not`() {
            let names = Self.reading.resolved.map(\.name)
            #expect(names == ["Plain", "Frozen", "Either", "Namespace.Inner", "Boxed", "Swift.String.Leading", "Shown"])
            #expect(Self.reading.subjects.map(\.name).contains("Namespace"))
        }

        @Test
        func `the declaration and its extensions declare conformances`() throws {
            let subjects = Self.reading.resolved
            let plain = try #require(subjects.first { $0.name == "Plain" })
            #expect(plain.declares(.equatable))
            #expect(!plain.declares(.sendable))
            let frozen = try #require(subjects.first { $0.name == "Frozen" })
            #expect(frozen.frozen)
            #expect(frozen.declares(.equatable))
            #expect(frozen.declares(.hashable))
            #expect(frozen.sendableWritten)
            let either = try #require(subjects.first { $0.name == "Either" })
            #expect(either.declares(.sendable))
            #expect(!either.sendableWritten)
            #expect(either.parameters == ["Left", "Right"])
        }

        @Test
        func `Sendable under a trait's clause is a declaration, and not one that is written without a condition`() throws {
            let source = """
                @frozen public struct Coded: Hashable { public let raw: Int }
                @frozen public struct Plain: Hashable { public let raw: Int }
                @frozen public struct Hosted: Hashable { public let raw: Int }
                #if Coder
                    extension Coded: Sendable {}
                #endif
                extension Plain: Sendable {}
                #if os(Linux)
                    extension Hosted: Sendable {}
                #endif
                """
            let subjects = Source.Swift.Conformance.Reading(source, file: "Sources/Kit/Kit.swift").resolved
            #expect(subjects.map(\.name) == ["Coded", "Plain", "Hosted"])
            #expect(subjects.allSatisfy { $0.declares(.sendable) })
            #expect(subjects.map(\.sendableWritten) == [false, true, true])
        }

        @Test
        func `a type that stores a weak or unowned reference is asked Sendable alone`() {
            let subjects = Source.Swift.Conformance.Reading(
                """
                public struct Weak { public weak var value: AnyObject? }
                public struct Unowned { private unowned let value: AnyObject }
                public struct Trapping { unowned(unsafe) let value: AnyObject }
                public struct Conditional {
                    #if canImport(SwiftUI)
                        weak var value: AnyObject?
                    #endif
                }
                public struct Plain {
                    let value: AnyObject
                    static weak var shared: AnyObject?
                    var computed: AnyObject? {
                        weak var local = value
                        return local
                    }
                }
                """,
                file: "Sources/Held.swift"
            ).resolved
            for subject in subjects {
                let asked = Source.Swift.Conformance.Name.allCases.filter(subject.asks)
                #expect(asked == (subject.name == "Plain" ? Source.Swift.Conformance.Name.allCases : [.sendable]), "\(subject.name)")
            }
            #expect(subjects.map(\.name) == ["Weak", "Unowned", "Trapping", "Conditional", "Plain"])
        }

        @Test
        func `a type with a deinit is asked Sendable alone`() {
            let subjects = Source.Swift.Conformance.Reading(
                """
                public struct Token: ~Copyable {
                    var id: Int
                    deinit {}
                }
                public struct Guarded: ~Copyable {
                    #if os(Linux)
                        deinit {}
                    #endif
                }
                public struct Outer {
                    public struct Inner: ~Copyable { deinit {} }
                }
                """,
                file: "Sources/Held.swift"
            ).resolved
            for subject in subjects {
                let asked = Source.Swift.Conformance.Name.allCases.filter(subject.asks)
                #expect(asked == (subject.name == "Outer" ? Source.Swift.Conformance.Name.allCases : [.sendable]), "\(subject.name)")
            }
            #expect(subjects.map(\.name) == ["Token", "Guarded", "Outer", "Outer.Inner"])
        }

        @Test
        func `a type under a platform clause keeps its condition`() throws {
            let shown = try #require(Self.reading.resolved.first { $0.name == "Shown" })
            #expect(shown.condition == "(canImport(SwiftUI))")
        }

        @Test
        func `the probe writes each generic parameter as Int and a target's type through its module`() throws {
            let subjects = Self.reading.resolved
            let either = try #require(subjects.first { $0.name == "Either" })
            let leading = try #require(subjects.first { $0.name == "Swift.String.Leading" })
            let inner = try #require(subjects.first { $0.name == "Namespace.Inner" })
            #expect(Self.reading.expression(of: either, module: "Kit") == "Kit::Either<Swift.Int, Swift.Int>")
            #expect(Self.reading.expression(of: leading, module: "Kit") == "Swift.String.Leading")
            #expect(Self.reading.expression(of: inner, module: "Kit") == "Kit::Namespace.Inner")
            #expect(Self.reading.parameters(of: either) == ["Left", "Right"])
        }

        @Test
        func `the probe asks each question on its own line, under the type's condition`() throws {
            let shown = try #require(Self.reading.resolved.first { $0.name == "Shown" })
            let plain = try #require(Self.reading.resolved.first { $0.name == "Plain" })
            let questions = [
                Source.Swift.Conformance.Question(subject: plain, conformance: .sendable, type: "Kit::Plain"),
                Source.Swift.Conformance.Question(subject: shown, conformance: .hashable, type: "Kit::Shown"),
            ]
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], questions: questions)
            let lines = probe.text.split(separator: "\n", omittingEmptySubsequences: false)
            let asked = try #require(probe.lines.first { $0.value == questions[0] }?.key)
            #expect(lines[asked - 1] == "    ask(sendable: Kit::Plain.self)")
            let placed = probe.lines.filter { $0.value == questions[1] }.keys.sorted()
            #expect(placed.map { lines[$0 - 1] } == ["    ask(hashable: Kit::Shown.self)", "    #warning(\"absent on this platform\")"])
            #expect(lines[placed[0] - 2] == "    #if (canImport(SwiftUI))")
        }

        @Test
        func `the probe asks a type named Protocol through an alias`() throws {
            let shown = try #require(Self.reading.resolved.first { $0.name == "Shown" })
            let plain = try #require(Self.reading.resolved.first { $0.name == "Plain" })
            let questions = [
                Source.Swift.Conformance.Question(subject: plain, conformance: .sendable, type: "Kit::Plain.`Protocol`"),
                Source.Swift.Conformance.Question(subject: shown, conformance: .hashable, type: "Kit::Shown.`Protocol`<Kit.Plain>"),
            ]
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], questions: questions)
            let lines = probe.text.split(separator: "\n", omittingEmptySubsequences: false)
            let placed = questions.map { question in probe.lines.filter { $0.value == question }.keys.sorted().map { lines[$0 - 1] } }
            #expect(placed[0] == ["    typealias ProbeAsked0 = Kit::Plain.`Protocol`", "    ask(sendable: ProbeAsked0.self)"])
            #expect(
                placed[1] == [
                    "    typealias ProbeAsked1 = Kit::Shown.`Protocol`<Kit.Plain>", "    ask(hashable: ProbeAsked1.self)",
                    "    #warning(\"absent on this platform\")",
                ]
            )
        }

        @Test
        func `the compiler's diagnostics answer the questions`() throws {
            let output = """
                \u{1B}[1m/tmp/p/Sources/ConformanceProbe/Probe.swift:8:5: \u{1B}[1;31merror: \u{1B}[1;39mtype 'Plain' does not conform to the 'Sendable' protocol\u{1B}[0;0m
                   |     `- error: type 'Plain' does not conform to the 'Sendable' protocol
                /tmp/p/Sources/ConformanceProbe/Probe.swift:9:5: error: global function 'ask(equatable:)' requires that 'Plain' conform to 'Equatable'
                /tmp/p/Sources/ConformanceProbe/Probe.swift:10:21: error: cannot find 'Kit::Nope' in scope
                /tmp/p/Sources/ConformanceProbe/Probe.swift:12:14: warning: absent on this platform
                """
            let diagnostics = Source.Swift.Conformance.Diagnostic.all(in: output)
            #expect(diagnostics.map(\.line) == [8, 9, 10, 12])
            #expect(diagnostics[0].file == "/tmp/p/Sources/ConformanceProbe/Probe.swift")
            let plain = try #require(Self.reading.resolved.first { $0.name == "Plain" })
            let sendable = Source.Swift.Conformance.Question(subject: plain, conformance: .sendable, type: "Kit::Plain")
            let equatable = Source.Swift.Conformance.Question(subject: plain, conformance: .equatable, type: "Kit::Plain")
            #expect(Source.Swift.Conformance.Answer.reading([diagnostics[0]], question: sendable) == .missing)
            #expect(Source.Swift.Conformance.Answer.reading([diagnostics[1]], question: equatable) == .missing)
            #expect(Source.Swift.Conformance.Answer.reading([diagnostics[2]], question: equatable) == .unknown("cannot find 'Kit::Nope' in scope"))
            #expect(Source.Swift.Conformance.Answer.reading([diagnostics[3]], question: equatable) == .absent)
            #expect(Source.Swift.Conformance.Answer.reading([], question: equatable) == nil)
        }

        @Test
        func `a failed Sendable conformance names its type`() {
            let diagnostics = Source.Swift.Conformance.Diagnostic.all(
                in: "/p/Sources/Kit/Kit.swift:6:35: error: stored property 'k' of 'Sendable'-conforming struct 'Holder' has non-Sendable type 'K'"
            )
            #expect(diagnostics.first?.sendableSubject == "Holder")
        }

        @Test
        func `an addition is conditional on each generic parameter and keeps the type's condition`() throws {
            let subjects = Self.reading.resolved
            let either = try #require(subjects.first { $0.name == "Either" })
            let shown = try #require(subjects.first { $0.name == "Shown" })
            let additions = [
                Source.Swift.Conformance.Addition(subject: either, conformance: .equatable, parameters: ["Left", "Right"]),
                Source.Swift.Conformance.Addition(subject: shown, conformance: .sendable, parameters: []),
            ]
            let source = """
                @frozen public enum Either<Left, Right> {
                    case left(Left)
                }

                #if canImport(SwiftUI)
                    public struct Shown {}
                #endif
                """
            let appended = Source.Swift.Conformance.Addition.appended(additions, to: source)
            #expect(
                appended.text == """
                    @frozen public enum Either<Left, Right> {
                        case left(Left)
                    }

                    #if canImport(SwiftUI)
                        public struct Shown {}

                        extension Shown: Swift.Sendable {}
                    #endif

                    extension Either: Swift.Equatable where Left: Swift.Equatable, Right: Swift.Equatable {}

                    """
            )
            #expect(appended.lines == [8: additions[1], 11: additions[0]])
        }

        @Test
        func `an addition stands in the clause that declares its type`() throws {
            let source = """
                #if Growth
                    extension Memory {
                        public struct Aligned {}
                    }
                #elseif Syntax
                    #if os(macOS)
                        public struct Deep {}
                    #endif
                #else
                    public struct Other {}
                #endif

                extension Memory {
                    #if Growth
                        public struct Plain {}
                    #else
                        public struct Small {}
                    #endif
                }

                """
            let reading = Source.Swift.Conformance.Reading(source, file: "Sources/Memory/Memory.swift")
            let additions = reading.resolved.map { Source.Swift.Conformance.Addition(subject: $0, conformance: .hashable, parameters: []) }
            #expect(additions.map(\.subject.name) == ["Memory.Aligned", "Deep", "Other", "Memory.Plain", "Memory.Small"])
            let appended = Source.Swift.Conformance.Addition.appended(additions, to: source)
            #expect(
                appended.text == """
                    #if Growth
                        extension Memory {
                            public struct Aligned {}
                        }

                        extension Memory.Aligned: Swift.Hashable {}
                    #elseif Syntax
                        #if os(macOS)
                            public struct Deep {}

                            extension Deep: Swift.Hashable {}
                        #endif
                    #else
                        public struct Other {}

                        extension Other: Swift.Hashable {}
                    #endif

                    extension Memory {
                        #if Growth
                            public struct Plain {}
                        #else
                            public struct Small {}
                        #endif
                    }

                    #if (Growth)
                        extension Memory.Plain: Swift.Hashable {}
                    #endif
                    #if !(Growth)
                        extension Memory.Small: Swift.Hashable {}
                    #endif

                    """
            )
            let lines = appended.text.split(separator: "\n", omittingEmptySubsequences: false)
            #expect(appended.lines.count == 5)
            for (line, addition) in appended.lines { #expect(lines[line - 1].contains(addition.line)) }
        }

        @Test
        func `a type that marks what it stores as secret is asked Sendable alone`() {
            let subjects = Source.Swift.Conformance.Reading(
                """
                import CPU
                public struct Key {
                    let words: [UInt64]
                    func used() { CPU.Secret.mark(self.words.span.bytes) }
                }
                public struct Condition {
                    let mask: UInt64
                    init(_ word: UInt64) { mask = CPU.Secret.mark(word >> 63) }
                }
                public struct Limb {
                    let low: UInt64
                }
                extension Limb {
                    var marked: UInt64 { CPU::CPU.Secret.mark(low) }
                }
                public struct Signer {
                    let count: Int
                    func sign(_ key: [UInt64]) { CPU.Secret.mark(key.span.bytes) }
                }
                public struct Pen {
                    let ink: Int
                    func used() { Page.mark(ink) }
                }
                """,
                file: "Sources/Key/Key.swift"
            ).resolved
            #expect(subjects.map(\.name) == ["Key", "Condition", "Limb", "Signer", "Pen"])
            #expect(subjects.map(\.secret) == ["words", "mask", "low", nil, nil])
            #expect(subjects.map { Source.Swift.Conformance.Name.allCases.filter($0.asks).count } == [1, 1, 1, 3, 3])
        }

        static let analysis = """
            public import SwiftSyntax
            public struct Analysis {
                public let cases: [Case]
                public struct Case { public let element: Kit.Node? }
                public struct Plain { public let count: Int }
            }
            public struct Named { let analysis: Analysis; static let node: ExprSyntax }
            public struct Written { let own: Own }
            struct Own {
                let node: ExprSyntax
                static func == (lhs: Self, rhs: Self) -> Bool { true }
            }
            public enum Choice { case one(Swift.Set<TokenSyntax>), two((Int) -> TypeSyntax) }
            """

        @Test
        func `a type that stores a syntax node, itself or through a type of the package, names the node`() {
            let reading = Source.Swift.Conformance.Reading(Self.analysis, file: "Sources/Kit/Kit.swift")
            #expect(reading.importsSyntax)
            let nodes: Swift.Set<Source.Swift.Conformance.Holding> = [
                .init(owner: "Analysis.Case", type: "Kit.Node"), .init(owner: "Own", type: "ExprSyntax"), .init(owner: "Choice", type: "TokenSyntax"),
            ]
            let found = reading.resolved.map { reading.node(of: $0, among: nodes)?.type }
            #expect(reading.resolved.map(\.name) == ["Analysis", "Analysis.Case", "Analysis.Plain", "Named", "Written", "Choice"])
            #expect(found == ["Kit.Node", "Kit.Node", nil, "Kit.Node", nil, "TokenSyntax"])
        }

        @Test
        func `the compiler is asked of each stored type inside its own type, once`() {
            let asked = Source.Swift.Conformance.Holding.asked(in: Self.analysis, without: [.init(owner: "Own", type: "ExprSyntax")])
            let lines = asked.text.split(separator: "\n", omittingEmptySubsequences: false)
            for (line, holding) in asked.lines { #expect(lines[line - 1] == "conformanceNode((\(holding.type)).self)") }
            #expect(
                Swift.Set(asked.lines.values) == [
                    .init(owner: "Analysis", type: "Case"), .init(owner: "Analysis.Case", type: "Kit.Node"), .init(owner: "Analysis.Plain", type: "Int"),
                    .init(owner: "Named", type: "Analysis"), .init(owner: "Written", type: "Own"),
                    .init(owner: "Choice", type: "Swift.Set<TokenSyntax>"), .init(owner: "Choice", type: "TokenSyntax"),
                ]
            )
        }

        @Test
        func `the digest of a declared Sendable holds the declaration's head and not its members`() throws {
            let places = try [
                "@frozen public struct Slug: Hashable, Sendable { let text: String }",
                "@frozen public struct Slug:\n    Hashable, Sendable\n{ let text: Substring }",
                "public struct Slug: Hashable, Sendable { let text: String }",
            ].map { try #require(Source.Swift.Conformance.Reading($0, file: "Sources/Slug.swift").resolved.first).identity }
            #expect(places[0].name == "Sources/Slug.swift Slug declared Sendable")
            #expect(places[0] == places[1])
            #expect(places[0].digest != places[2].digest)
        }

        @Test
        func `an unconditional Sendable is taken out of a declaration and an extension`() {
            let text = """
                @frozen public struct A: Sendable {}
                public struct B: Hashable, Swift.Sendable {}
                public struct C: Sendable, Hashable {}
                public struct D: @unchecked Sendable {}
                public struct E: Sendable {}
                extension F: Sendable {}
                extension G: Sendable where T: Sendable {}
                """
            let removed = Source.Swift.Conformance.text(removingSendableFrom: text, keys: ["A", "B", "C", "D", "F", "G"])
            #expect(
                removed == """
                    @frozen public struct A {}
                    public struct B: Hashable {}
                    public struct C: Hashable {}
                    public struct D: @unchecked Sendable {}
                    public struct E: Sendable {}
                    extension F {}
                    extension G: Sendable where T: Sendable {}
                    """
            )
        }

        @Test
        func `a name in backticks keeps its space in the probe and in the key`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public enum `Object Code` {}
                extension `Object Code` {
                    public struct `Held Value` {}
                }
                """,
                file: "Sources/Object Code/Object Code.swift"
            )
            let subject = try #require(reading.resolved.first)
            #expect(subject.name == "`Object Code`.`Held Value`")
            #expect(subject.key == "Object Code.Held Value")
            #expect(reading.expression(of: subject, module: "Object_Code") == "Object_Code::`Object Code`.`Held Value`")
        }

        @Test
        func `an unanswered question is legitimate only when a given argument misses a requirement`() {
            let unmet = [
                "type 'Int' does not conform to protocol 'Cursor.`Protocol`'",
                "'C<T>.D' requires the types 'Int' and 'UInt8' be equivalent",
                "'G' requires that 'Int' be a class type",
                "'L' requires that 'Never' inherit from 'K'",
            ]
            for message in unmet { #expect(!Source.Swift.Conformance.Answer.unknown(message).broken, "\(message)") }
            let broken = [
                "cannot find 'Object_Code::ObjectCode' in scope",
                "'Hidden' is inaccessible due to 'internal' protection level",
                "type 'Name' does not conform to protocol 'P'",
                "not answered",
            ]
            for message in broken { #expect(Source.Swift.Conformance.Answer.unknown(message).broken, "\(message)") }
            #expect(!Source.Swift.Conformance.Answer.missing.broken)
        }

        @Test
        func `a key has no backticks, Swift prefix or module selector`() {
            #expect(Source.Swift.Conformance.key("Swift.String.`Leading`") == "String.Leading")
            #expect(Source.Swift.Conformance.key("Either::Either.Left") == "Either.Left")
        }

        @Test
        func `a generic parameter gets a type that meets its requirement`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public struct Map<Value, Failure: Swift.Error> {}
                public struct Tolerance<Scalar> where Scalar: BinaryFloatingPoint {}
                extension Swift.ArraySlice {
                    public struct Checkpoint {}
                }
                public enum Error {
                    public struct Code {}
                }
                """,
                file: "Sources/Kit/Kit.swift"
            )
            let names = reading.resolved.map { reading.expression(of: $0, module: "Error") }
            #expect(
                names == [
                    "Error::Map<Swift.Int, Swift.Never>", "Error::Tolerance<Swift.Double>", "Swift.ArraySlice<Swift.Int>.Checkpoint", "Error.Code",
                ]
            )
        }
    }

    extension `Source.Swift.Conformance Tests` {
        @Test
        func `a type nested in another target's generic type gets every argument on its path`() throws {
            let shared = Source.Swift.Conformance.Reading(
                "public struct Shared<Value: Swift.Sendable> {}",
                file: "Sources/Shared/Shared.swift"
            )
            var source = Source.Swift.Conformance.Reading(
                "extension Shared { public struct Source<Failure: Swift.Error> { public struct Status {} } }",
                file: "Sources/Shared Source/Shared.Source.swift"
            )
            var whole = shared
            whole.merge(source)
            source.borrow(from: whole, libraries: [(shared, "Shared"), (source, "Shared_Source")])
            let status = try #require(source.resolved.first { $0.name == "Shared.Source.Status" })
            #expect(source.expression(of: status, module: "Shared_Source") == "Shared<Swift.Int>.Source<Swift.Never>.Status")
            #expect(source.parameters(of: status) == ["Value", "Failure"])
        }

        @Test
        func `a protocol constraint gets a type that declares the protocol`() throws {
            var reading = Source.Swift.Conformance.Reading(
                """
                public protocol Key {}
                public struct First: Key { public var x: Int }
                public struct Second: Key, Sendable, Hashable { public var x: Int }
                public struct Box<K: Key, Items: Swift.Collection, Other: Missing> {}
                public protocol Unmet {}
                public struct Lone<U: Unmet> {}
                """,
                file: "Sources/Kit/Kit.swift"
            )
            reading.borrow(from: reading, libraries: [(reading, "Kit")])
            let box = try #require(reading.resolved.first { $0.name == "Box" })
            let lone = try #require(reading.resolved.first { $0.name == "Lone" })
            #expect(reading.expression(of: box, module: "Kit") == "Kit::Box<Kit::Second, Swift.Array<Swift.Int>, Swift.Int>")
            #expect(reading.expression(of: lone, module: "Kit") == "Kit::Lone<Swift.Int>")
            let refused = Source.Swift.Conformance.Answer.unknown("requires the types 'Second.Element' and 'UInt8' be equivalent")
            #expect(refused.broken)
            #expect(!refused.broken(given: reading.conformers.map(\.type)))
        }

        static let written = """
            public struct Plain {
                public var x: Int
            }

            public struct Boxed: Equatable, Sendable {}

            extension Plain: Sendable {}

            public enum Mode: Hashable {
                case on
            }

            """

        static func change(_ name: String, _ conformance: Source.Swift.Conformance.Name, removal: Bool) throws -> Source.Swift.Conformance.Change {
            let reading = Source.Swift.Conformance.Reading(Self.written, file: "Sources/Kit/Kit.swift")
            let subject = try #require(reading.resolved.first { $0.name == name })
            return removal
                ? .removal(.init(subject: subject, conformance: conformance, type: "Kit::\(name)"))
                : .addition(.init(subject: subject, conformance: conformance, parameters: []))
        }

        @Test
        func `a removed Sendable leaves the declaration and takes an extension that names only it`() throws {
            let changes = [try Self.change("Plain", .sendable, removal: true), try Self.change("Boxed", .sendable, removal: true)]
            let text = Source.Swift.Conformance.Change.text(Self.written, file: "Sources/Kit/Kit.swift", applying: changes)
            #expect(
                text == """
                    public struct Plain {
                        public var x: Int
                    }

                    public struct Boxed: Equatable {}

                    public enum Mode: Hashable {
                        case on
                    }

                    """
            )
        }

        @Test
        func `an added conformance is appended to the file of its type's declaration only`() throws {
            let change = try Self.change("Mode", .sendable, removal: false)
            let text = Source.Swift.Conformance.Change.text(Self.written, file: "Sources/Kit/Kit.swift", applying: [change])
            #expect(text == Self.written + "\nextension Mode: Swift.Sendable {}\n")
            #expect(Source.Swift.Conformance.Change.text(Self.written, file: "Sources/Kit/Other.swift", applying: [change]) == Self.written)
        }

        @Test(.hang)
        func `a change that does not build is left out with its reason and the others are written`() async throws {
            let failing = try Self.change("Plain", .hashable, removal: false)
            let changes = [
                try Self.change("Mode", .sendable, removal: false), failing,
                try Self.change("Plain", .sendable, removal: true), try Self.change("Boxed", .hashable, removal: false),
            ]
            var tried: [[Source.Swift.Conformance.Change]] = []
            let settled = await Source.Swift.Conformance.settled(changes) { attempt async -> String? in
                tried.append(attempt)
                return attempt.contains(failing) ? "it does not build: Kit.swift:1: type 'Plain' does not conform to protocol 'Hashable'" : nil
            }
            #expect(settled.kept == [changes[0], changes[2], changes[3]])
            #expect(settled.refused == [failing: "it does not build: Kit.swift:1: type 'Plain' does not conform to protocol 'Hashable'"])
            #expect(tried.count == 5)
            #expect(await Source.Swift.Conformance.settled(changes) { _ async -> String? in nil }.kept == changes)
        }

        @Test
        func `a parameter constrained to a class is given a class`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public final class Base {}
                public struct Weak<Value: AnyObject> {}
                public struct Held<Value> where Value: Base {}
                public struct Plain<Value: Sendable> {}
                """,
                file: "Sources/Kit/Kit.swift"
            )
            let subjects = reading.resolved
            #expect(subjects.map { reading.expression(of: $0, module: "Kit") } == ["Kit::Weak<ProbeObject>", "Kit::Held<Base>", "Kit::Plain<Swift.Int>"])
            #expect(subjects.map(reading.classed) == [true, true, false])
            #expect(Source.Swift.Conformance.Probe(imports: ["Kit"], questions: []).text.contains("final class ProbeObject: Swift.Sendable, Swift.Hashable"))
        }

        @Test
        func `a type named Type on the path is asked through an alias`() throws {
            let reading = Source.Swift.Conformance.Reading("public enum H { public enum `Type` { public struct Attribute {} } }\n", file: "Sources/Kit/Kit.swift")
            let subject = try #require(reading.resolved.last)
            let type = try #require(reading.expression(of: subject, module: "Kit"))
            let probe = Source.Swift.Conformance.Probe(imports: ["Kit"], questions: [.init(subject: subject, conformance: .sendable, type: type)])
            #expect(probe.text.contains("typealias ProbeAsked0 = Kit::H.`Type`.Attribute\n    ask(sendable: ProbeAsked0.self)"))
        }

        @Test
        func `an ambiguous root type named like its module is asked again with the module selector`() throws {
            let reading = Source.Swift.Conformance.Reading("public enum Test { public struct Case {} }\n", file: "Sources/Test/Test.swift")
            let subject = try #require(reading.resolved.last)
            let question = Source.Swift.Conformance.Question(subject: subject, conformance: .sendable, type: "Test.Case")
            let again = reading.selected(question, module: "Test", after: .unknown("ambiguous use of 'Test'"))
            #expect(again?.type == "Test::Test.Case")
            #expect(reading.selected(question, module: "Test", after: .unknown("other")) == nil)
        }

        @Test
        func `an extension of a standard type is asked inside a function with the standard type's parameters`() throws {
            let reading = Source.Swift.Conformance.Reading(
                """
                public protocol Parsing {}
                extension Swift.Optional where Wrapped: Parsing { public struct Parser {} }
                extension Swift.Array where Element: Equatable { public struct Parser<Input: Swift.Collection> where Input.Element == Element {} }
                """,
                file: "Sources/Kit/Kit.swift"
            )
            let questions = reading.resolved.map { subject in
                reading.generic(.init(subject: subject, conformance: .sendable, type: "A"), module: "Kit", after: "be equivalent")
            }
            #expect(questions.map { $0?.type } == ["Swift.Optional<Wrapped>.Parser", "Swift.Array<Element>.Parser<Input>"])
            #expect(questions.first??.generics?.constraints == ["Wrapped: Parsing"])
            #expect(questions.last??.generics?.parameters == ["Element: Swift.Sendable & Swift.Hashable", "Input: Swift.Collection & Swift.Sendable & Swift.Hashable"])
        }

        @Test
        func `a parameter that only a conditional conformance constrains to a class is given a class`() {
            let reading = Source.Swift.Conformance.Reading(
                "public struct Incoming<V: ~Copyable> {}\nextension Incoming: Sendable where V: AnyObject {}\n",
                file: "Sources/Kit/Kit.swift"
            )
            #expect(reading.resolved.map { reading.expression(of: $0, module: "Kit") } == ["Kit::Incoming<ProbeObject>"])
        }
    }
#endif
