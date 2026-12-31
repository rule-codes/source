#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift+names Tests` {
        static func plan(_ source: Swift.String) -> Source.Swift.Plan {
            Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
        }

        @Test
        func `the module of a type that only an argument of a value's type names is imported`() {
            let source = """
                public enum Mail {
                    public static func client(over client: Client) -> Int { 0 }
                }
                """
            var types = Source.Swift.types(in: source)
            types.merge(.known(in: "public struct Octet { public init() {} }", module: "Octets", traits: []))
            types.merge(
                .known(
                    in: """
                        public struct Reply<Content> { public init(status: Int) {} }
                        public struct Client {
                            public init(send: @escaping (Int) -> Reply<[Octet]>) {}
                        }
                        """,
                    module: "Clients",
                    traits: []
                )
            )
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.contains { $0.declaration == "Mail.client(over:)" }, "\(plan.refusals.map(\.reason))")
            #expect(plan.imports.contains("Octets"), "\(plan.imports) \(plan.values.map(\.type))")
            #expect(plan.imports.contains("Clients"))
        }

        @Test
        func `a type a where clause states is not looked up again in the scope of the declaration`() {
            let source = """
                public struct Storage<Element> {
                    public struct Contiguous<Bound> {
                        public init() {}
                    }
                }
                public enum Buffer {
                    public struct Storage<Base> {}
                    public struct Linear<S> {
                        public init(_ storage: S) {}
                    }
                }
                extension Buffer.Linear where S == Storage<UInt8>.Contiguous<Int> {
                    public func filled(_ other: S) -> Int { 0 }
                }
                """
            let plan = Self.plan(source)
            let written = plan.values.flatMap { [$0.type, $0.expression] } + plan.calls.flatMap { $0.setup + [$0.expression] }
            #expect(plan.calls.contains { $0.declaration == "Buffer.Linear.filled(_:)" }, "\(plan.refusals.map(\.reason))")
            #expect(!written.contains { $0.contains("Buffer.Storage<") }, "\(written)")
        }

        @Test
        func `a declaration alone under its name may be recorded with its types too`() {
            let declarations = Source.Swift.declarations(in: "extension Kit { public func pick(_ index: Int) -> Int { 0 } }")
            let recorded: Swift.Set<Swift.String> = ["Kit.pick(_: Int)", "Kit.pick(_:)", "Kit.pick(_: UInt)"]
            #expect(
                Source.Swift.entries(recorded: recorded, in: declarations)
                    == ["Kit.pick(_: Int)": "Kit.pick(_:)", "Kit.pick(_:)": "Kit.pick(_:)", "Kit.pick(_: UInt)": "Kit.pick(_: UInt)"]
            )
        }

        @Test
        func `a declaration with a clause may be recorded without it when it stands alone`() {
            let declarations = Source.Swift.declarations(in: "extension Kit { public func pick<T>(_ index: T) where T: Hashable {} }")
            #expect(
                Source.Swift.entries(recorded: ["Kit.pick(_: T)", "Kit.pick(_: T) where T: Hashable"], in: declarations)
                    == ["Kit.pick(_: T)": "Kit.pick(_:)", "Kit.pick(_: T) where T: Hashable": "Kit.pick(_:)"]
            )
        }
    }
#endif
