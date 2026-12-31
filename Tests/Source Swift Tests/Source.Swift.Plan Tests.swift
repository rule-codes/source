#if SwiftSyntax
    import Source
    import Testing
    @testable import Source_Swift

    @Suite
    struct `Source.Swift.Plan Tests` {
        static let source = """
            public struct Leaf: Sendable { public init(size: Int) {} }
            public struct Branch: Sendable { public init(leaf: Leaf) {} }
            public struct Tree: Sendable {
                public init(branch: Branch) {}
                public func grow(name: String) -> Int { 0 }
            }
            public func alone(_ flag: Bool) -> Int { 0 }
            """

        static var plan: Source.Swift.Plan { Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source)) }

        @Test
        func `a value that is gone takes the values made from it, and their calls`() throws {
            let plan = Self.plan
            let leaf = try #require(plan.values.first { $0.type == "Leaf" })
            #expect(leaf.maker == nil)
            let kept = plan.removing(values: [leaf.name], calls: [])
            #expect(kept.calls.map(\.declaration) == ["Leaf.init(size:)", "alone(_:)"])
            #expect(kept.growth.isEmpty)
            #expect(kept.values.map(\.type).sorted() == ["Bool", "Int"])
            #expect(kept.refusals == plan.refusals)
        }

        @Test
        func `a value no call uses is dropped, one that another value uses is kept`() throws {
            let plan = Self.plan
            let kept = plan.removing(values: [], calls: Swift.Set(plan.calls.filter { $0.declaration != "Tree.init(branch:)" }.map(\.test)))
            #expect(kept.calls.map(\.declaration) == ["Tree.init(branch:)"])
            let types = kept.removing(values: [], calls: Swift.Set(kept.growth.map(\.test))).values.map(\.type)
            #expect(types == ["Int", "Leaf", "Branch"])
        }

        @Test
        func `the types that a call's values are made from without an argument are told, through each other and for a grown call too`() throws {
            let source = "public struct Big { public init() {} }\npublic struct Box { public init(big: Big) {}; public func hold(_ text: String) -> Int { 0 }; public func run() {} }"
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            for declaration in ["Box.run()", "Box.init(big:)"] {
                #expect(plan.bare(under: try #require(plan.calls.first { $0.declaration == declaration }).test) == ["bare Big"], "\(declaration)")
            }
            #expect(plan.bare(under: try #require(plan.growth.first { $0.declaration == "Box.hold(_:)" }).test) == ["bare Big"])
            #expect(plan.bare(under: "no test").isEmpty)
        }

        @Test
        func `a member at the end of a call, and the call it forwards to, select their module too`() throws {
            let source = "public struct Leaf { public init() {}; public var size: Int { 0 }; public var sizes: Int { 0 } }"
            var plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let size = try #require(plan.calls.first { $0.declaration == "Leaf.size" })
            plan.calls = [
                .init(test: size.test, expression: size.expression, expected: 0, uses: size.uses, declaration: size.declaration, forwarded: "a.size + a.sizes", identity: "", labels: "", values: "")
            ]
            let selected = plan.selecting(members: [size.test: "ambiguous use of 'size'"], of: "Kit")
            #expect(selected.calls.first?.expression.hasSuffix(".Kit::size") == true)
            #expect(selected.calls.first?.forwarded == "a.Kit::size + a.sizes")
        }

        @Test
        func `a call refused as ambiguous selects the member from its module, once`() throws {
            let plan = Self.plan
            let grow = try #require(plan.calls.first { $0.declaration == "Tree.grow(name:)" })
            let messages = [grow.test: "ambiguous use of 'grow'"]
            let selected = plan.selecting(members: messages, of: "Kit")
            let again = try #require(selected.calls.first { $0.test == grow.test })
            #expect(again.expression.contains(".Kit::grow("))
            #expect(selected.selecting(members: messages, of: "Kit") == selected)
            #expect(plan.selecting(members: [grow.test: "no such member 'grow'"], of: "Kit") == plan)
        }
    }
#endif
