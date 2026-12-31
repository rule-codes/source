#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift+values Tests` {
        static func plan(_ source: Swift.String, knowing more: Source.Swift.Types = .init()) -> Source.Swift.Plan {
            var types = Source.Swift.types(in: source)
            types.merge(more)
            return Source.Swift.plan(Source.Swift.declarations(in: source), types: types, vocabulary: .sample)
        }

        static func expression(_ plan: Source.Swift.Plan, _ declaration: Swift.String) -> Swift.String? {
            plan.calls.first { $0.declaration == declaration }?.expression
        }

        @Test
        func `a namespace written in backticks is not read as a type named by its first word`() {
            let source = """
                public enum `Run Kit` {
                    public struct Body: Sendable {
                        public init() {}
                    }
                }
                public enum Other {
                    public struct Run: Sendable {}
                }
                public enum API {}
                extension API {
                    public struct Run: Sendable {}
                    public struct Batch: Sendable {
                        public init(items: [`Run Kit`.Body]) {}
                    }
                }
                """
            let plan = Self.plan(source)
            #expect(plan.refusals.isEmpty)
            #expect(plan.values.contains { $0.expression == "`Run Kit`.Body()" })
        }

        @Test
        func `a member typealias of a UTF-8 view is given one, also where the function takes it inout`() {
            let source = """
                public enum Grammar {
                    public struct Line: Sendable {
                        public init() {}
                    }
                }
                public protocol Parsing {
                    associatedtype Input
                }
                extension Grammar.Line: Parsing {
                    public typealias Input = Substring.UTF8View
                    public func parse(_ input: inout Input) -> Int { 0 }
                }
                """
            let plan = Self.plan(source)
            #expect(plan.refusals.isEmpty)
            #expect(Self.expression(plan, "Grammar.Line.parse(_:)")?.hasSuffix(".parse(&argument1)") == true)
            #expect(plan.values.contains { $0.expression == "Swift.Substring(\"a\").utf8" })
        }

        @Test
        func `a literal type of a generic float is the standard type's own`() {
            let source = """
                public struct Scale<Scalar: BinaryFloatingPoint>: Sendable {
                    public init() {}
                    public func whole(_ value: Scalar.IntegerLiteralType) -> Int { 0 }
                    public func part(_ value: Scalar.FloatLiteralType) -> Int { 0 }
                }
                """
            let plan = Self.plan(source)
            #expect(plan.refusals.isEmpty)
        }

        @Test
        func `a half and an extended float are given a value, spelled with its module`() {
            let plan = Self.plan(
                "public enum Kit {\n    public static func half(_ value: Float16) -> Int { 0 }\n    public static func long(_ value: Float80) -> Int { 0 }\n}"
            )
            #expect(plan.refusals.isEmpty)
            #expect(plan.values.map { "\(Source.Swift.qualified($0.type)) = \($0.expression)" } == ["Swift.Float16 = 1.5", "Swift.Float80 = 1.5"])
        }

        @Test
        func `a protocol named without any gives the value of its existential`() {
            func plan(_ keyword: Swift.String) -> Source.Swift.Plan {
                Self.plan(
                    """
                    public protocol Shape {}
                    public struct Dot: Shape { public init() {} }
                    public enum Kit {
                        public static func encode(_ value: \(keyword)Encodable) -> Int { 0 }
                        public static func draw(_ shape: \(keyword)Shape) -> Int { 0 }
                        public static func both(_ value: \(keyword)Encodable & Sendable) -> Int { 0 }
                    }
                    """
                )
            }
            let (bare, stated) = (plan(""), plan("any "))
            #expect(bare.refusals.isEmpty)
            #expect(bare.calls.map(\.values) == stated.calls.map(\.values))
            #expect(bare.calls.map(\.identity) == stated.calls.map(\.identity))
            #expect(bare.values.contains { $0.type == "any Encodable" })
        }

        @Test
        func `a nested type named like a standard protocol is no existential`() {
            let plan = Self.plan(
                """
                public enum Kit {
                    public struct Clock { public init() {} }
                    public static func read(_ clock: Clock) -> Int { 0 }
                }
                """
            )
            #expect(plan.values.map(\.expression).contains { $0.hasSuffix("Clock()") }, "\(plan.values)")
        }

        @Test
        func `an extension of a nested type sees no member of the type around it, as the compiler does`() {
            let source = """
                public struct Storage<Resource> {
                    public struct Contiguous<Element> { public init() {} }
                }
                public struct Buffer<S> {
                    public struct Storage<T> { public init() {} }
                    public struct Linear { public init() {} }
                }
                extension Buffer.Linear {
                    public enum Builder {
                        public static func build<E, R>(_ values: [E], in resource: R) -> Buffer<Storage<R>.Contiguous<E>>.Linear
                        where S == Storage<R>.Contiguous<E> { .init() }
                        public static func take(_ storage: Storage<Int>.Contiguous<Int>) -> Int { 0 }
                    }
                }
                """
            let plan = Self.plan(source)
            let calls = plan.calls.map(\.expression) + plan.growth.flatMap { $0.sizes.map(\.expression) }
            #expect(calls.contains { $0.contains(" as Buffer<Storage<Swift.Int>.Contiguous<Swift.Int>>.Linear") }, "\(calls)")
            #expect(!calls.contains { $0.contains(".Storage<") && $0.contains(" as ") }, "\(calls)")
            #expect(plan.values.contains { $0.type == "Storage<Int>.Contiguous<Int>" }, "\(plan.values)")
        }

        @Test
        func `an extension of a type alias leaves it the alias it is`() {
            let source = """
                public enum Kit { public static func read(at index: Index<Int>) -> Int { 0 } }
                """
            var more = Source.Swift.Types.known(in: "public typealias Index<Element> = Tagged<Element, Ordinal>", module: "Index")
            more.merge(.known(in: "extension Index<Bit> { public var mask: Int { 0 } }", module: "Bit_Vector"))
            let plan = Self.plan(source, knowing: more)
            #expect(plan.refusals.isEmpty, "\(plan.refusals)")
            #expect(plan.values.map(\.expression) == ["1"])
        }

        @Test
        func `a generic initializer that can fail is read as the optional it gives`() {
            let plan = Self.plan("public struct Box { public init?<Value>(_ value: Value) { nil } }")
            #expect(plan.calls.map(\.expression) == ["((Box(Self.value1)) as Box?)"])
        }

        @Test
        func `an async initialiser makes no value, since a value is made outside an async context`() {
            let source = """
                public struct Box: Sendable {
                    public init() async {}
                    public var size: Int { 0 }
                }
                """
            let plan = Self.plan(source)
            #expect(Self.expression(plan, "Box.init()") == "await Box()")
            #expect(plan.refusals.map(\.declaration) == ["Box.size"])
        }

        @Test
        func `a type that takes a literal is given one`() {
            let source = """
                public struct Code: ExpressibleByIntegerLiteral, Sendable {
                    public init(integerLiteral value: IntegerLiteralType) {}
                    public var next: Int { 0 }
                }
                public struct Name: Sendable {
                    public var count: Int { 0 }
                }
                extension Name: ExpressibleByStringLiteral {
                    public init(stringLiteral value: StringLiteralType) {}
                }
                public func show(_ code: Code, _ name: Name) -> Int { 0 }
                """
            let plan = Self.plan(source)
            #expect(plan.values.contains { $0.type == "Code" && $0.expression == "1" })
            #expect(plan.values.contains { $0.type == "Name" && $0.expression == "\"a\"" })
            #expect(Self.expression(plan, "show(_:_:)") != nil)
            #expect(Self.expression(plan, "Name.count") != nil)
        }

        @Test
        func `a static function of the type makes its value when nothing else does`() {
            let source = """
                public struct Box: Sendable {
                    public static func make(size: Int) -> Box { fatalError() }
                    public var size: Int { 0 }
                }
                """
            let plan = Self.plan(source)
            #expect(plan.values.contains { $0.type == "Box" && $0.expression.hasPrefix("Box.make(size: Self.") })
            #expect(Self.expression(plan, "Box.size") != nil)
        }

        @Test
        func `a value stated by hand once is taken by every declaration of its type`() {
            let source = """
                public struct Box: Sendable {
                    public var size: Int { 0 }
                    public func fits(_ other: Box) -> Bool { true }
                }
                """
            let stated = Source.Swift.values(
                in: """
                    #if (os(macOS) || os(Linux)) && !DEBUG
                        import Kit

                        extension Allocations {
                            static let box: Kit.Box = .stated
                        }
                    #endif
                    """
            )
            #expect(stated == ["Kit.Box": ".stated"])
            let plan = Self.plan(source, knowing: .init(values: stated))
            #expect(plan.refusals.isEmpty)
            #expect(plan.values.filter { $0.expression == ".stated" }.count == 1)
            #expect(Self.expression(plan, "Box.fits(_:)") != nil)
        }

        @Test
        func `a protocol from a lower module is met by that module's conforming type`() {
            let source = """
                import Lower

                public func render<T: Drawable>(_ shape: T) -> Int { 0 }
                """
            let lower = Source.Swift.Types.known(
                in: """
                    public protocol Drawable {}
                    public struct Square: Drawable, Sendable {
                        public init() {}
                    }
                    """,
                module: "Lower"
            )
            #expect(Self.plan(source).refusals.first?.reason.hasPrefix("no known type conforms") == true)
            let plan = Self.plan(source, knowing: lower)
            #expect(plan.refusals.isEmpty)
            #expect(Self.expression(plan, "render(_:)") == "(render(Self.value1) as Swift.Int)")
            #expect(plan.values.first?.type == "Square")
        }

        @Test
        func `an initializer generic only in what its function throws gives a value`() throws {
            let plan = Self.plan(
                """
                public struct Text<Value> {
                    public init<Failure: Swift.Error>(_ text: String, read: (String) throws(Failure) -> Value) {}
                }
                public struct Price { public init(value: Text<Int>) {} }
                public struct Shop {
                    public init() {}
                    public func offer(_ price: Price) {}
                }
                """
            )
            let offer = try #require(plan.calls.first { $0.declaration == "Shop.offer(_:)" }, "\(plan.refusals)")
            #expect(plan.values.contains { $0.expression.hasPrefix("Text<Int>(") })
            #expect(offer.uses.count > 1)
        }
    }
#endif
