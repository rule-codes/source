#if SwiftSyntax
    import Source
    import Testing
    @testable import Source_Swift

    @Suite struct `Source.Swift.Types.Shared Tests` {
        typealias Read = Source.Swift.Types.Shared.Read

        static func read(_ files: [Swift.String]) -> Read {
            var types = Source.Swift.Types()
            for file in files { types.merge(Source.Swift.types(in: file)) }
            return (files.flatMap { Source.Swift.declarations(in: $0) }, types)
        }

        static func plans(original: [Swift.String], fork: [Swift.String]) -> (original: Source.Swift.Plan, fork: Source.Swift.Plan) {
            var (original, fork) = (read(original), read(fork))
            let shared = Source.Swift.Types.Shared(original: original, fork: fork)
            original.types.shared = shared
            fork.types.shared = shared
            return (Source.Swift.plan(original.declarations, types: original.types), Source.Swift.plan(fork.declarations, types: fork.types))
        }

        static func values(_ plan: Source.Swift.Plan, _ declaration: Swift.String) -> Swift.String? {
            plan.calls.first { $0.declaration == declaration }?.values
        }

        static let document = "public struct Document {\n    public init() {}\n    public var root: Int { 0 }\n}"
        static let builders = "extension Document {\n    public init(count: Int) {}\n}"

        @Test
        func `two files in either order give a call the same receiver`() {
            let apart = [[Self.document, Self.builders], [Self.builders, Self.document]].map { files in
                let read = Self.read(files)
                return Self.values(Source.Swift.plan(read.declarations, types: read.types), "Document.root")
            }
            #expect(apart[0] != apart[1])
            let plans = Self.plans(original: [Self.builders, Self.document], fork: [Self.document, Self.builders])
            #expect(Self.values(plans.original, "Document.root") == "Document; Document(count: 1: Int)")
            #expect(Self.values(plans.fork, "Document.root") == Self.values(plans.original, "Document.root"))
        }

        @Test
        func `an initializer the fork added gives no receiver, and one it dropped leaves other values`() {
            let added = "extension Document {\n    public init(name: String) {}\n}"
            let more = Self.plans(original: [Self.document], fork: [added, Self.document])
            #expect(Self.values(more.fork, "Document.root") == "Document; Document(): Document")
            #expect(Self.values(more.original, "Document.root") == Self.values(more.fork, "Document.root"))
            let other = Self.plans(original: [Self.document], fork: [Self.document.replacing("init()", with: "init(name: String)")])
            #expect(Self.values(other.original, "Document.root") != Self.values(other.fork, "Document.root"))
        }

        @Test
        func `two files in either order give a generic call the same conforming type`() {
            let kinds = ["A", "B"].map { "public struct \($0): Kind { public init() {} }" }
            let base = "public protocol Kind {}\npublic enum Kit { public static func take<K: Kind>(_ kind: K) -> Int { 0 } }"
            let plans = Self.plans(original: [base] + kinds, fork: [base] + kinds.reversed())
            #expect(Self.values(plans.fork, "Kit.take(_:)") != nil)
            #expect(Self.values(plans.fork, "Kit.take(_:)") == Self.values(plans.original, "Kit.take(_:)"))
        }

        @Test
        func `each overload of an operator has an identity of its own, whichever way an existential is spelled`() {
            let source = """
                public struct Big {
                    public init() {}
                    public static func * (_ a: Big, _ b: Big) -> Big { a }
                    public static func * (lhs: Big, rhs: Double) -> Big { a }
                    public func read(_ value: any Encodable, _ other: (any Encodable)?) -> Int { 0 }
                }
                """
            let calls = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source)).calls
            #expect(calls.filter { $0.labels == "Big.*(_:_:)" }.map(\.identity) == ["Big.*(_:Big,_:Big)", "Big.*(_:Big,_:Double)"])
            #expect(calls.map(\.identity).contains("Big.read(_:Encodable,_:Encodable?)"))
        }

        @Test
        func `what two readings share is written in order, each name at its first place`() {
            let shared = Source.Swift.Types.Shared(makers: ["b", "a", "b", "c"], conformers: ["Z", "Y"])
            #expect(shared.makers == ["b": 0, "a": 1, "c": 3])
            #expect(shared.text == "b\na\nc\n\nZ\nY")
            #expect(Source.Swift.Types.Shared().text == "\n\n")
        }
    }
#endif
