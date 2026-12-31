#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Forward Tests` {
        static let source = """
            public enum VaultContracts {}

            extension VaultContracts {
                public struct API: API.Interface, Sendable {
                    public protocol Interface {}
                }
            }

            extension VaultContracts.API: HTTP.Interface {}

            extension VaultContracts.API {
                public struct Query: Sendable {
                    public init(filter: String?, size: Int32?) {}
                }
            }

            public enum Vault {}

            extension Vault {
                public typealias API = VaultContracts.API

                public struct Failure: Error {}

                public struct Reply: Sendable {}

                public struct Path: Sendable {
                    package let contract: VaultContracts.API

                    public init(_ api: VaultContracts.API) { contract = api }
                }
            }

            extension Vault.Path {
                public struct Project: Sendable {
                    package let contract: VaultContracts.API
                    package let projectId: String
                }
            }

            extension Vault.Path {
                public func project(_ projectId: String) -> Vault.Path.Project { .init(contract: contract, projectId: projectId) }
            }

            extension Vault.Path.Project {
                public struct Secrets: Sendable {
                    package let contract: VaultContracts.API
                    package let projectId: String
                }
            }

            extension Vault.Path.Project {
                public var secrets: Vault.Path.Project.Secrets { .init(contract: contract, projectId: projectId) }
            }

            extension Vault.Path.Project.Secrets {
                public func list(filter: String? = nil, size: Int32? = nil) async throws(Vault.Failure) -> Vault.Reply {
                    try await self.contract.projects.secrets.list(
                        projectId: self.projectId,
                        VaultContracts.API.Query(filter: filter, size: size)
                    ).body
                }

                public func delete(_ name: String, force: Bool = false) async throws(Vault.Failure) {
                    _ = try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name, force: force)
                }

                public func twice(_ name: String) async throws(Vault.Failure) {
                    try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name)
                    try await self.contract.projects.secrets.delete(projectId: self.projectId, name: name)
                }
            }
            """

        static let graph = """
            public enum GraphQL {}
            extension GraphQL {
                public struct Fields<Object> { public init() {} }
                public struct Choice<Object, Value> { public init() {} }
                public struct Reply<Value> {}
            }

            public enum Shop {}
            extension Shop {
                public enum Query {}
                public enum Item {}
                public struct Failure: Error {}
                public struct API: API.Interface, Sendable { public protocol Interface {} }
                public struct Path: Sendable {
                    package let contract: Shop.API
                    public init(_ api: Shop.API) { contract = api }
                }
            }
            extension Shop.API: HTTP.Interface {}

            extension GraphQL.Fields<Shop.Item> {
                public func label(language: String) -> GraphQL.Choice<Shop.Item, String> {
                    .init("label", [.init("language", language)])
                }
                public func related<Value>(
                    after cursor: String? = nil,
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Item, Value> {
                    .init("related", [.init("after", cursor)], choosing: choose(.init())) { $0 }
                }
                public func on<Value>(
                    _: Shop.Item.Type,
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Item, Value?> {
                    .init(on: "Item", choose(.init()))
                }
            }

            extension GraphQL.Fields<Shop.Query> {
                public func item<Value>(
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) -> GraphQL.Choice<Shop.Query, Value?> {
                    .init("item", choosing: choose(.init())) { $0.optional }
                }
            }

            extension Shop.Path {
                public struct Query: Sendable { package let contract: Shop.API }
                public var query: Shop.Path.Query { .init(contract: contract) }
            }

            extension Shop.Path.Query {
                public func item<Value>(
                    _ choose: (GraphQL.Fields<Shop.Item>) -> GraphQL.Choice<Shop.Item, Value>
                ) async throws(Shop.Failure) -> GraphQL.Reply<Value?> {
                    try await self.asked(GraphQL.Fields<Shop.Query>().item(choose), named: "item")
                }

                private func asked<Value>(_ choice: GraphQL.Choice<Shop.Query, Value>, named name: String) async throws(Shop.Failure) -> GraphQL.Reply<Value> {
                    try await choice.send(named: name) { (request: GraphQL.Request) async throws(Shop.Failure) in
                        try await self.contract.create(request.query)
                    }
                }
            }
            """

        @Test
        func `a field that returns a choice is held to the initializer it calls`() throws {
            let plan = Self.plan(Self.graph)
            let calls = Dictionary(plan.calls.map { ($0.declaration, $0) }) { first, _ in first }
            let label = try #require(calls["GraphQL.Fields<Shop.Item>.label(language:)"], "\(plan.calls.map(\.declaration)) \(plan.refusals)")
            #expect(try #require(label.forwarded).hasPrefix("Self.apart { GraphQL.Choice<Shop.Item, Swift.String>.init("))
            #expect(label.allowed == 0)
            let on = try #require(calls["GraphQL.Fields<Shop.Item>.on(_:_:)"])
            #expect(try #require(on.forwarded).contains(".init(on: \"Item\", Self."))
            #expect(on.allowed == 1)
            let item = try #require(calls["GraphQL.Fields<Shop.Query>.item(_:)"])
            #expect(try #require(item.forwarded).contains("choosing: Self."))
            #expect(try #require(item.forwarded).hasSuffix("{ $0.optional } }"))
            #expect(item.allowed == 1)
        }

        @Test
        func `a default the forwarded initializer leaves out is written with its type`() throws {
            let plan = Self.plan(Self.graph)
            let related = try #require(plan.calls.first { $0.declaration == "GraphQL.Fields<Shop.Item>.related(after:_:)" }, "\(plan.refusals)")
            #expect(try #require(related.forwarded).contains("(nil as Swift.String?)"))
        }

        @Test
        func `a method that sends a choice is held to the same choice sent`() throws {
            let plan = Self.plan(Self.graph)
            let item = try #require(plan.calls.first { $0.declaration == "Shop.Path.Query.item(_:)" }, "\(plan.refusals)")
            let sent = try #require(item.forwarded)
            #expect(sent.hasPrefix("try? await GraphQL.Fields<Shop.Query>().item({ _ in Self."))
            #expect(sent.contains(".send(named: \"item\") { (request: GraphQL.Request) async throws(Shop.Failure) in"))
            #expect(sent.contains("try await Self."))
            #expect(item.allowed == 1)
        }

        static func plan(_ source: String) -> Source.Swift.Plan {
            Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source), vocabulary: .sample)
        }

        static func inlined(_ expression: String, in plan: Source.Swift.Plan) -> String {
            plan.values.reversed().reduce(expression) { $0.replacing("Self.\($1.name)", with: $1.expression) }
        }

        @Test
        func `a chain of calls starts at an interface that answers each request`() throws {
            let plan = Self.plan(Self.source)
            let api = try #require(plan.values.first { $0.type == "VaultContracts.API" }, "\(plan.refusals)")
            #expect(api.expression.hasPrefix("VaultContracts.API(sending: {"))
            #expect(plan.imports.contains("HTTP_Router"))
            let steps = plan.calls.filter { ["Vault.Path.project(_:)", "Vault.Path.Project.secrets"].contains($0.declaration) }
            #expect(steps.map(\.expected) == [0, 0])
            #expect(steps.allSatisfy { $0.forwarded == nil })
        }

        @Test
        func `a chain method is held to the call it forwards to`() throws {
            let plan = Self.plan(Self.source)
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let api = try #require(plan.values.first { $0.type == "VaultContracts.API" }).name
            let list = try #require(calls["Vault.Path.Project.Secrets.list(filter:size:)"])
            let sent = try #require(list.forwarded)
            #expect(
                Self.inlined(sent.replacing("Self.\(api)", with: "api"), in: plan)
                    == "try? await api.projects.secrets.list( projectId: \"a\", VaultContracts.API.Query(filter: nil, size: nil) ).body"
            )
            let delete = try #require(calls["Vault.Path.Project.Secrets.delete(_:force:)"]?.forwarded)
            #expect(
                Self.inlined(delete.replacing("Self.\(api)", with: "api"), in: plan)
                    == "try? await api.projects.secrets.delete(projectId: \"a\", name: \"a\", force: false)"
            )
            #expect(list.uses.contains(api))
        }

        @Test
        func `a method that does more than forward keeps the number its result gives`() throws {
            let plan = Self.plan(Self.source)
            let twice = try #require(plan.calls.first { $0.declaration == "Vault.Path.Project.Secrets.twice(_:)" })
            #expect(twice.forwarded == nil)
            #expect(twice.expected == 0)
        }

        @Test
        func `a method that forwards to a value that is no interface keeps the number its result gives`() throws {
            let plan = Self.plan(
                """
                public struct Engine: Sendable {
                    public init() {}
                    public func run(_ speed: Int) async -> Int { speed }
                }
                public struct Car: Sendable {
                    package let engine: Engine
                    public init(engine: Engine) { self.engine = engine }
                    public func drive(speed: Int) async -> Int { await self.engine.run(speed) }
                }
                """
            )
            let drive = try #require(plan.calls.first { $0.declaration == "Car.drive(speed:)" })
            #expect(drive.forwarded == nil)
        }

        static func forward(_ method: Swift.String) -> Source.Swift.Forward? {
            Source.Swift.declarations(in: "extension Car { public \(method) }").first?.forward
        }

        @Test
        func `a method that forwards is read as the text, stored values and parameters of its call`() {
            let drive = Self.forward("func drive(at speed: Int = 1, _ `in`: Int) async -> Int { await self.`engine`.run(speed, self.gear, in: `in`) }")
            #expect(drive?.receiver == "engine")
            #expect(
                drive?.parts == [
                    .stored("engine"), .text(".run("), .parameter(0, fallback: "1"), .text(", "), .stored("gear"), .text(", in: "),
                    .parameter(1, fallback: nil), .text(")"),
                ]
            )
            let implicit = Self.forward("func drive() async -> Int {\n self.engine.run(Speed.fast)\n}")
            #expect(implicit?.parts == [.stored("engine"), .text(".run(Speed.fast)")])
            #expect(Self.forward("func drive() async throws { return try await self.engine.run() }")?.receiver == "engine")
            #expect(Self.forward("func drive(_: Int, _: Int) async { _ = await self.engine.run() }")?.receiver == "engine")
        }

        @Test(
            arguments: [
                "func drive() async { }", "func drive() async { await self.engine.run(); stop() }", "func drive() async { await self.engine.run(speed) }",
                "func drive() async { await self.engine.run { 1 } }", "func drive() async -> Int { await self.engine.speed }",
                "func drive() async { await engine.run() }", "func drive() async { try? await self.engine.run() }",
                "func drive() async { speed = await self.engine.run() }", "func drive() { self.engine.run() }", "var speed: Int { get async { await self.engine.run() } }",
                "func drive() async { await self.engine.run(Self.speed) }",
            ]
        )

        func `a method that does anything else forwards nothing`(method: Swift.String) {
            let forward = Self.forward(method)
            #expect(forward == nil, "\(Swift.String(describing: forward))")
        }

        @Test
        func `a method that forwards a value nothing makes is held to no call`() throws {
            let source = Self.source.replacing("package let projectId: String", with: "package let projectId: Unknown")
            let list = try #require(Self.plan(source).calls.first { $0.declaration == "Vault.Path.Project.Secrets.list(filter:size:)" })
            #expect(list.forwarded == nil)
        }

        @Test
        func `a method that calls a private one is read as the private one's call, with its own arguments`() {
            let asked = "private func asked(_ a: Int, _ b: Int) async { await self.engine.run(b, a) }"
            let sent = Self.forward("func drive(_ x: Int) async { await self.asked(x, 1) }; \(asked)")
            #expect(sent?.receiver == "engine")
            #expect(sent?.parts == [.stored("engine"), .text(".run("), .text("1"), .text(", "), .parameter(0, fallback: nil), .text(")")])
        }

        @Test
        func `a method that calls a private one whose body cannot be read is held to the private one`() {
            for body in ["await self.engine.run(speed)", "await self.engine.run(f())"] {
                let forward = Self.forward("func drive(_ g: @escaping () -> Int) async { await self.asked(g) }; private func asked(_ f: @escaping () -> Int) async { \(body) }")
                #expect(forward?.receiver == "asked")
            }
            #expect(Self.forward("func drive() async { await self.asked(speed) }; private func asked(_ a: Int) async { await self.engine.run(a) }") == nil)
        }

        @Test
        func `a method that calls a function it was given takes one, also through a private method or in a closure`() {
            let asked = "private func asked(_ a: Int) async { await self.engine.run(a) }"
            let given = Self.forward("func drive(_ choose: @escaping () -> Int) async { await self.asked(choose()) }; \(asked)")
            #expect(given?.takesFunction == true)
            #expect(given?.parts.contains(.produced(0)) == true)
            #expect(Self.forward("func drive() async { await self.asked(1) }; \(asked)")?.takesFunction == false)
            for closure in ["{ a in a.run() }", "{ (_ a: Int) in a }", "{ $0 }"] {
                let forward = Self.forward("func drive() async { await self.asked(\(closure)) }; \(asked)")
                #expect(forward?.receiver == "engine")
                #expect(forward?.takesFunction == true)
            }
            #expect(Self.forward("func drive() async { await self.asked({ a in b.run(a) }) }; \(asked)") == nil)
        }

        @Test
        func `a choice whose initializer takes what cannot be read is held to none, nor is one made outside the fields`() throws {
            #expect(Self.forward("func label() -> GraphQL.Choice<Shop.Item, String> { .init(language) }") == nil)
            let elsewhere = Self.graph + "\nextension Shop.Path { public func label() -> GraphQL.Choice<Shop.Item, String> { .init(\"label\") } }"
            #expect(try #require(Self.plan(elsewhere).calls.first { $0.declaration == "Shop.Path.label()" }).forwarded == nil)
            let unknown =
                Self.graph
                + "\nextension GraphQL.Fields<Shop.Item> { public func open(_ choose: () -> Unknown = { x }) -> GraphQL.Choice<Shop.Item, String> { .init(\"open\", choose()) } }"
            #expect(try #require(Self.plan(unknown).calls.first { $0.declaration == "GraphQL.Fields<Shop.Item>.open(_:)" }).forwarded == nil)
        }

        @Test
        func `a choice uses the value of a defaulted function that its initializer takes`() throws {
            let source =
                Self.graph
                + "\nextension GraphQL.Fields<Shop.Item> { public func open(_ choose: () -> Bool = { true }) -> GraphQL.Choice<Shop.Item, String> { .init(\"open\", choose()) } }"
            let plan = Self.plan(source)
            let open = try #require(plan.calls.first { $0.declaration == "GraphQL.Fields<Shop.Item>.open(_:)" })
            let value = try #require(plan.values.first { $0.type == "Bool" }).name
            #expect(open.forwarded == "Self.apart { GraphQL.Choice<Shop.Item, Swift.String>.init(\"open\", Self.\(value)) }")
            #expect(open.uses.last == value)
        }
    }
#endif
