#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Holding Tests` {
        static func node(_ text: Swift.String, _ nodes: Swift.Set<Source.Swift.Conformance.Holding>) -> Source.Swift.Conformance.Holding? {
            let reading = Source.Swift.Conformance.Reading(text, file: "Sources/Kit/Kit.swift")
            return reading.resolved.first.flatMap { reading.node(of: $0, among: nodes) }
        }

        @Test func `the nearest node is named, through generic arguments, enclosing types and types that hold each other`() {
            let text = """
                public struct A { let b: B; let c: C<Int>; let d: E }
                struct B { let a: A; let b: B; let far: Far }
                struct C<T> { let near: Node }
                struct Far { let node: Deep }
                extension A { struct E { let f: E; let none: None } }
                struct E { let wrong: Wrong }
                """
            let near = Source.Swift.Conformance.Holding(owner: "C", type: "Node")
            let far = Source.Swift.Conformance.Holding(owner: "Far", type: "Deep")
            #expect(Self.node(text, [near, far]) == near)
            #expect(Self.node(text, [far]) == far)
            #expect(Self.node(text, [.init(owner: "E", type: "Wrong")]) == nil)
            #expect(Self.node(text, [.init(owner: "A.E", type: "None")]) == .init(owner: "A.E", type: "None"))
        }

        @Test func `what a type stores under each clause is looked at`() {
            let text = "#if A\n    public struct B { let c: C }\n#else\n    public struct B { let d: Node }\n#endif"
            #expect(Self.node(text, [.init(owner: "B", type: "Node")]) == .init(owner: "B", type: "Node"))
        }

        @Test func `the question stands at the end of each type, in the order of the file, and the rest of the file stays`() {
            let text = "struct A {\n    let b: C<\n        D\n    >\n    struct E { let f: G }\n}\nlet h = 1"
            let asked = Source.Swift.Conformance.Holding.asked(in: text, without: [.init(owner: "A", type: "D")])
            let head = """

                @available(*, deprecated, message: "\(Source.Swift.Conformance.Holding.marker)") private static func conformanceNode<T: SwiftSyntax::SyntaxProtocol>(_: T.Type) {}
                private static func conformanceNode<T: ~Swift.Copyable & ~Swift.Escapable>(_: T.Type) {}
                private static func conformanceNodes() {

                """
            #expect(
                asked.text
                    == "struct A {\n    let b: C<\n        D\n    >\n    struct E { let f: G \(head)conformanceNode((G).self)\n}\n}\n\(head)conformanceNode((C<         D     >).self)\n}\n}\nlet h = 1"
            )
            #expect(asked.lines == [9: .init(owner: "A.E", type: "G"), 16: .init(owner: "A", type: "C<\n        D\n    >")])
        }

        @Test func `a file that stores nothing new is not changed`() {
            let text = "struct A { let b: C; let c: C }"
            #expect(Source.Swift.Conformance.Holding.asked(in: text, without: []).lines.count == 1)
            let asked = Source.Swift.Conformance.Holding.asked(in: text, without: [.init(owner: "A", type: "C")])
            #expect(asked.text == text)
            #expect(asked.lines.isEmpty)
        }
    }
#endif
