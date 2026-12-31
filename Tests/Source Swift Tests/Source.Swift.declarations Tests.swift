#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.declarations Tests` {
        static func names(_ source: Swift.String) -> [Swift.String] { Source.Swift.declarations(in: source).map(\.spelled) }

        static func refusals(_ source: Swift.String) -> [Swift.String: Swift.String] {
            Source.Swift.declarations(in: source).reduce(into: [:]) { $0[$1.spelled] = $1.refusal }
        }

        @Test
        func `declarations that differ by their result alone are told by it, one without a result as Void`() {
            func signatures(_ source: Swift.String) -> [Swift.String] {
                Source.Swift.distinguishing(results: Source.Swift.declarations(in: source)).map(\.signature)
            }
            #expect(signatures("public func f() {}\npublic func f() -> Int { 0 }") == ["f() -> Void", "f() -> Int"])
            #expect(signatures("public func f(_ a: Int) {}\npublic func f(_ a: inout Int) -> Int { 0 }").allSatisfy { !$0.contains("->") })
        }

        @Test
        func `an extension written inside a type is not read, and what stands after it keeps its owner`() {
            let source = """
                public struct Kit {
                    extension Other { public func inner() {} }
                    public func after() {}
                }
                public func top() {}
                extension Shelf {
                    extension Other { public func inner() {} }
                    public func last() {}
                }
                public func end() {}
                """
            #expect(Self.names(source) == ["Kit.after()", "top()", "Shelf.last()", "end()"])
        }

        @Test
        func `a type ends where its braces do, of whatever kind it is`() {
            let source = """
                public struct A { public class B { public func b() {} }; public enum C { public actor D { public nonisolated func d() {} } }; public func a() {} }
                public func top() {}
                """
            #expect(Self.names(source) == ["A.B.b()", "A.C.D.d()", "A.a()", "top()"])
            let shapes = Source.Swift.shapes(in: source)
            #expect(shapes.keys.sorted() == ["A", "A.B", "A.C", "A.C.D"])
            #expect(shapes.filter(\.value.isClass).keys.sorted() == ["A.B", "A.C.D"])
            #expect(shapes.filter(\.value.isActor).keys.sorted() == ["A.C.D"])
            #expect(Source.Swift.declarations(in: source).map(\.levels) == [["A", "A.B"], ["A", "A.C", "A.C.D"], ["A"], []])
        }

        @Test
        func `a member is public by its own word or its extension's, and never in a hidden scope`() {
            let source = """
                public extension Kit {
                    func a() {}
                    internal func b() {}
                    private(set) static var c: Int { get { 0 } set {} }
                    fileprivate static let d: Int = 0
                }
                internal extension Kit { public func e() {} }
                @_spi(Inner) extension Kit { public func f() {} }
                @available(*, unavailable) extension Kit { public func g() {} }
                extension Kit { open func h() {}; func i() {}; public func _j() {}; public var _k: Int { 0 } }
                public struct _Kit { public func l() {} }
                struct Inner { public struct Deep { public func m() {} } }
                @available(macOS 27, *) public func n() {}
                @available(*, obsoleted: 1) public func o() {}
                @_disfavoredOverload public func p() {}
                @available(macOS, deprecated: 1) public func q() {}
                #if os(Linux)
                    @inlinable
                #endif
                public func r() {}
                """
            #expect(Self.names(source) == ["Kit.a()", "Kit.c", "Kit.h()", "n()", "r()"])
        }

        @Test
        func `an operator is read by its place, and one of no known place is not`() {
            let source = """
                extension Kit {
                    public static func < (a: Kit, b: Kit) -> Bool { true }
                    public static prefix func ! (a: Kit) -> Bool { true }
                    public static postfix func % (a: Kit) -> Bool { true }
                    public static func ~ (a: Kit) -> Bool { true }
                    public static func `in`() {}
                    public static func ñ() {}
                }
                """
            #expect(Source.Swift.declarations(in: source).map(\.kind) == [.infixOperator, .prefixOperator, .postfixOperator, .staticFunction, .staticFunction])
        }

        @Test
        func `what a count cannot keep or reach is refused with its reason`() {
            let source = """
                public struct Held: ~Copyable { public consuming func end() {}; public func peek() {} }
                public struct Lent: ~ Escapable { public init(_ value: Int) {} }
                public actor Clerk { public func work() {}; public nonisolated func free() {}; public static func make() {}; public var size: Int { 0 } }
                extension Kit {
                    public func pointer() -> UnsafePointer<Int> { p }
                    public func view() -> some P & ~Copyable { v }
                    public func span() -> any P & ~Escapable { v }
                    public static let guessed = other()
                    public var shown: Int { mutating _read { yield v } }
                    public var read: Int { _read { yield v } }
                    public func wide<let N: Int>(_ value: Box<N>) {}
                    public func many<each T>(_ value: repeat each T) {}
                    public func plain<T>(_ value: T) {}
                }
                """
            #expect(
                Self.refusals(source) == [
                    "Held.end()": "consumes a noncopyable value, which a count cannot call twice",
                    "Lent.init(_:)": "makes a nonescapable value, which a count cannot keep",
                    "Clerk.work()": "a member isolated to an actor, called with await",
                    "Clerk.size": "a member isolated to an actor, called with await",
                    "Kit.pointer()": "returns an unsafe value", "Kit.view()": "returns a noncopyable value", "Kit.span()": "returns a noncopyable value",
                    "Kit.guessed": "its type is not written", "Kit.shown": "lends a value of what it mutates, which a count cannot keep",
                    "Kit.wide(_:)": "a value generic or a parameter pack", "Kit.many(_:)": "a value generic or a parameter pack",
                ]
            )
        }

        @Test
        func `the type of a constant is read from the initializer of its owner`() {
            let source = """
                extension Kit {
                    public static let a = Kit(1), b = Self(1), c = Self.init(1), d: Kit = .init(1), e: Int = 0
                    public static let f: Never = stop()
                    public let g: Int = 0
                    public static let (h, i): (Int, Int) = (0, 1)
                }
                """
            let read = Source.Swift.declarations(in: source)
            #expect(read.map(\.name) == ["a", "b", "c", "d", "e"])
            #expect(read.map(\.result) == ["Kit", "Kit", "Kit", "Kit", "Int"])
            #expect(read.allSatisfy { $0.stored })
        }

        @Test
        func `a getter's effects are the property's, and a subscript's its own`() {
            let source = """
                extension Kit {
                    public var a: Int { get async throws { 0 } }
                    public var b: Int { get throws { 0 } }
                    public var c: Int { _read { yield 0 } }
                    public subscript(_ i: Int, by j: Int = 0) -> Int { get async { 0 } }
                    public static subscript(at i: Int) -> Self { get throws { self } }
                    public class subscript(name: Int) -> Int { 0 }
                    subscript(hidden i: String) -> Int { 0 }
                public subscript(never i: Int) -> Never { stop() }
                }
                """
            let read = Source.Swift.declarations(in: source)
            #expect(read.map(\.spelled) == ["Kit.a", "Kit.b", "Kit.c", "Kit.subscript(_:by:)", "Kit.subscript(at:)", "Kit.subscript(_:)"])
            #expect(read.map(\.isAsync) == [true, false, false, true, false, false])
            #expect(read.map(\.throwing) == [true, true, false, false, true, false])
            #expect(read.map(\.kind) == [.instanceProperty, .instanceProperty, .instanceProperty, .instanceSubscript, .staticSubscript, .staticSubscript])
            #expect(read[4].result == "Kit")
        }

        @Test
        func `a parameter is read without its ownership and attributes`() {
            let source = "public func run(_ a: borrowing Int, b: inout Kit, c: @autoclosure () -> Bool, d: (@Sendable (Int, Int) -> String)?, e: @escaping () -> Void = {}) {}"
            let parameters = Source.Swift.declarations(in: source).first?.parameters ?? []
            #expect(parameters.map(\.label) == [nil, "b", "c", "d", "e"])
            #expect(parameters.map(\.type) == ["Int", "Kit", "Bool", "(@Sendable (Int, Int) -> String)?", "() -> Void"])
            #expect(parameters.map(\.isInout) == [false, true, false, false, false])
            #expect(parameters.map(\.defaulted) == [false, false, false, false, true])
            #expect(parameters.map { $0.closure?.arity } == [nil, nil, nil, 2, 0])
            #expect(parameters.map { $0.closure?.result } == [nil, nil, nil, "String", "Void"])
        }

        @Test
        func `a case without a label holds an unnamed value, and one in a hidden enum is not read`() {
            let source = """
                extension Kit {
                    public enum Mode { case a(_ size: Int), b(name: String = "x"), c }
                    enum Hidden { case d }
                }
                """
            let read = Source.Swift.declarations(in: source)
            #expect(read.map(\.spelled) == ["Kit.Mode.a(_:)", "Kit.Mode.b(name:)", "Kit.Mode.c"])
            #expect(read[1].parameters.map(\.defaulted) == [true])
        }

        @Test
        func `a requirement is read from each form of a clause`() {
            let source = """
                extension Kit where T: A & Swift.Sendable, T.Element == Int, U: ~Copyable {
                    public func run<V: B, let N: Int>(_ v: V) where V: AnyObject, V: C {}
                    public init<W>(_ w: W) where W: AnyObject {}
                    public func trivial<X>(_ x: X) where X: _Trivial {}
                }
                """
            let read = Source.Swift.declarations(in: source)
            #expect(
                read.map(\.constrained) == [
                    "Kit.run(_: V) where N == 2, T.Element == Int, T: A & Sendable, V: AnyObject, V: B, V: C", "Kit.init(_: W) where T.Element == Int, T: A & Sendable, W: AnyObject",
                    "Kit.trivial(_: X) where T.Element == Int, T: A & Sendable, X: _Trivial",
                ]
            )
            #expect(read.map(\.generics) == [["V", "N"], ["W"], ["X"]])
        }

        @Test
        func `a memberwise initializer takes each stored property that can still be set`() {
            let source = """
                @Memberwise
                public struct Box {
                    public let a: Int
                    public var b: Int = 1
                    public let c: Int = 2
                    public var d: Int?
                    public private(set) var e: Int
                    @Default(3) public let f: Int
                    public static var g: Int = 0
                    public var h: Int { 0 }
                }
                @Memberwise
                public struct Hidden { public let a: Int; let b: Int }
                @Memberwise
                struct Inner { public let a: Int }
                @Memberwise
                public struct Pair { public let (a, b): (Int, Int) }
                """
            let made = Source.Swift.declarations(in: source).filter { $0.kind == .initializer }
            #expect(made.map(\.spelled) == ["Box.init(a:b:d:e:f:)"])
            #expect(made.first?.parameters.map(\.defaulted) == [false, true, true, false, true])
            #expect(made.first?.levels == ["Box"])
            #expect(made.first?.stored == true)
            #expect(Source.Swift.shapes(in: source)["Box"]?.fields == ["a": "Int", "b": "Int", "c": "Int", "d": "Int?", "e": "Int", "f": "Int"])
        }

        @Test
        func `a protocol and an alias are read with their names, levels and parameters`() {
            let source = """
                public enum Kit {
                    public protocol `Reading`<Element, Failure>: A, B & C { associatedtype Element; associatedtype Failure }
                    public typealias List<T> = [T]
                    public struct Box: A, ~Copyable {}
                }
                public protocol Plain {}
                """
            let types = Source.Swift.types(in: source)
            #expect(types.protocols == ["Kit.Reading": ["A", "B", "C"], "Plain": []])
            #expect(types.primaries == ["Kit.Reading": ["Element", "Failure"]])
            #expect(types.aliases["Kit.List"]?.type == "[T]")
            #expect(types.aliases["Kit.List"]?.scope == "Kit")
            #expect(types.generic == ["Kit.List": ["T"]])
            #expect(types.levels == ["Kit.List": ["Kit"]])
            #expect(types.conformances.map(\.type) == ["Kit.Box"])
            #expect(types.conformances.map(\.protocols) == [["A"]])
            #expect(types.conformances.map(\.scope) == ["Kit"])
            #expect(types.shapes["Kit.Box"]?.isHeldNowhere == true)
            #expect(types.shapes["Kit.Box"]?.isNonescapable == false)
            #expect(types.shapes["Kit"]?.isHeldNowhere == false)
        }

        @Test
        func `the modules a file imports are told by how it imports them`() {
            let source = """
                import A
                public import B
                internal import C
                import D.E
                public import struct F.G
                import struct H.I
                #if os(Linux)
                    import J
                    #if DEBUG
                        public import K
                    #endif
                    internal import L
                    let x = 1
                #endif
                """
            #expect(Source.Swift.imports(in: source) == ["A", "B", "F"])
            #expect(Source.Swift.passed(in: source) == ["B", "F", "K"])
            #expect(Source.Swift.guarded(in: source) == ["J", "K"])
            #expect(Source.Swift.written(in: source) == ["A", "B", "C", "J", "K", "L"])
            #expect(Source.Swift.exported(in: "@_exported import A\nimport B\n@testable import C") == ["A"])
        }

        @Test
        func `a declaration only Embedded Swift lacks is read, what stands in the other branch is not`() {
            let source = """
                #if !hasFeature(Embedded)
                    public func a() {}
                #else
                    public func b() {}
                #endif
                #if hasFeature(Embedded)
                    public func c() {}
                #elseif os(Linux)
                    public func d() {}
                #endif
                """
            #expect(Self.names(source) == ["a()", "d()"])
        }

        @Test
        func `an accessor of an instance may be isolated, one written nonisolated not`() {
            let source = """
                extension Kit { public func a() {}; public nonisolated func b() {}; public static func c() {}; public var d: Int { 0 } }
                nonisolated extension Kit { public func e() {} }
                """
            #expect(Source.Swift.declarations(in: source).map(\.isIsolable) == [true, false, false, true, false])
        }

        @Test
        func `a property that is observed is stored, one with a getter is not`() {
            let source = """
                @Memberwise
                public struct Box {
                    public var a: Int { didSet {} }
                    public var b: Int { willSet {} }
                    public var c: Int { get { 0 } }
                }
                """
            #expect(Source.Swift.declarations(in: source).first?.spelled == "Box.init(a:b:)")
        }
    }
#endif
