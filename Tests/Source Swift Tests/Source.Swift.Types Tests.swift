#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Types Tests` {
        typealias Types = Source.Swift.Types

        @Test
        func `what the first types say stays when others are added`() {
            func types(_ word: Swift.String) -> Types {
                .init(
                    shapes: ["Kit": .init(parameters: [word], requirements: [])],
                    protocols: ["P": [word]],
                    primaries: ["P": [word]],
                    conformances: [.init(type: "Kit", protocols: [word])],
                    aliases: ["A": (type: word, scope: nil)],
                    generic: ["A": [word]],
                    levels: ["A": [word]],
                    declarations: [.init(kind: .freeFunction, owner: nil, name: word, parameters: [], result: nil)],
                    modules: ["Kit": word],
                    values: ["Kit": word],
                    shadowing: ["Int": word]
                )
            }
            var merged = types("first")
            merged.merge(types("second"))
            #expect(merged.shapes["Kit"]?.parameters == ["first"])
            #expect([merged.protocols["P"], merged.primaries["P"], merged.generic["A"], merged.levels["A"]] == Swift.Array(repeating: ["first"], count: 4))
            #expect([merged.aliases["A"]?.type, merged.modules["Kit"], merged.values["Kit"], merged.shadowing["Int"]] == Swift.Array(repeating: "first", count: 4))
            #expect(merged.conformances.map(\.protocols) == [["first"], ["second"]])
            #expect(merged.declarations.map(\.name) == ["first", "second"])
            var empty = Types()
            empty.merge(types("second"))
            #expect(empty.shapes.keys.sorted() == ["Kit"])
            #expect([empty.protocols["P"], empty.primaries["P"], empty.generic["A"], empty.levels["A"]] == Swift.Array(repeating: ["second"], count: 4))
            #expect([empty.aliases["A"]?.type, empty.modules["Kit"], empty.values["Kit"], empty.shadowing["Int"]] == Swift.Array(repeating: "second", count: 4))
        }

        @Test
        func `a name is resolved through the aliases on its path`() {
            let types = Types(
                shapes: ["Real.Box": .init(parameters: [], requirements: [])],
                aliases: [
                    "Short": (type: "Real", scope: nil), "Real.Box.Inner": (type: "Other", scope: "Real.Box"), "Self1": (type: "Kit.Self1", scope: nil),
                    "Own": (type: "Own.Inner", scope: nil), "List": (type: "[Int]", scope: nil), "Real.Other": (type: "Deep.End", scope: "Real"),
                    "Real.Deep": (type: "Bottom", scope: nil),
                ]
            )
            #expect(types.canonical("Short.Box") == "Real.Box")
            #expect(types.canonical("Short.Box.Inner.Leaf") == "Bottom.End.Leaf")
            #expect(types.canonical("Self1.Leaf") == "Self1.Leaf")
            #expect(types.canonical("Own.Leaf") == "Own.Leaf")
            #expect(types.canonical("List") == "List")
            #expect(types.canonical("Short<Int>") == "Short<Int>")
            #expect(types.canonical("Unknown.Leaf") == "Unknown.Leaf")
            #expect(types.canonical("").isEmpty)
        }

        @Test
        func `a type nested in another module's type is selected, a type of its own root is not`() {
            let source = """
                extension Other.Part { public struct Leaf { public init() {} } }
                public struct Kit { public init() {} }
                extension Kit { public struct Leaf { public init() {} } }
                extension Far { public func run() {} }
                """
            let types = Source.Swift.types(in: source)
            #expect(types.selected(among: Source.Swift.declarations(in: source)) == ["Other.Part.Leaf"])
        }

        @Test
        func `the standard names a file declares are the module's`() {
            #expect(Types.shadowing(in: "public struct String {}\npublic struct Set {}\npublic struct Kit {}", module: "Kit") == ["String": "Kit", "Set": "Kit"])
        }

        @Test
        func `a module's declarations know their module and whether a trait gates them`() {
            let source = "extension Kit.`Box` {\npublic func a() {}\n#if Fast\npublic func b() {}\n#endif\n}\npublic func c() {}"
            let types = Types.known(in: source, module: "Kit", traits: ["Fast"])
            #expect(types.declarations.map(\.name) == ["a", "b", "c"])
            #expect(types.declarations.map(\.isGated) == [false, true, false])
            #expect(types.declarations.map(\.module) == ["Kit", "Kit", "Kit"])
            #expect(types.modules == ["Kit.Box": "Kit"])
        }
    }
#endif
