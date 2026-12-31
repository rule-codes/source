#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift Tests` {
        static let source = """
            extension Kit {
                public enum Mode: Sendable {
                    case fast
                    case slow(Int)
                }

                public struct Box: Sendable {
                    public let size: Int
                    public init(size: Int, mode: Kit.Mode) { self.size = size }
                    public var doubled: Int { size * 2 }
                    public func name(prefix: String) -> String { prefix }
                    public static func make(_ count: UInt8) -> Box { Box(size: Int(count), mode: .fast) }
                    public mutating func grow() -> Int { 0 }
                    func hidden() -> Int { 0 }
                    @available(*, deprecated, renamed: "doubled")
                    public var twice: Int { doubled }
                    public func parse() throws -> Int { 0 }
                    public func map<T>(_ value: T) -> T { value }
                    public func run(_ body: () -> Void) -> Int { 0 }
                }

                struct Internal {
                    public static func secret() -> Int { 0 }
                }
            }

            public func top(_ flag: Bool) -> Int { 0 }

            extension Kit {
                public struct Shelf: Sendable {
                    public init(_ boxes: [Box]) {}
                    public init?(label: String) { nil }
                    public var count: Int { 0 }
                }
            }
            """

        @Test
        func `a value generic takes the number an extension states`() {
            let source = """
                public struct Grid<let Rows: Int, let Columns: Int> {
                    public init() {}
                }

                extension Grid where Rows == 3, Columns == 3 {
                    public static var square: Int { 0 }
                }

                extension Grid where Rows == Columns, Columns == 4 {
                    public static var large: Int { 0 }
                }

                extension Grid {
                    public static var any: Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let expressions = plan.calls.map(\.expression)
            #expect(expressions.contains("Grid<3, 3>.square"))
            #expect(expressions.contains("Grid<4, 4>.large"))
            #expect(expressions.contains("Grid<2, 2>.any"))
        }

        @Test
        func `a nested type keeps what the extension around it states`() {
            let source = """
                public struct Grid<let Rows: Int> {}

                extension Grid where Rows == 4 {
                    public struct Rigid {
                        public init() {}
                    }
                }

                extension Grid.Rigid {
                    public static var still: Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.map(\.expression).contains("Grid<4>.Rigid.still"))
        }

        @Test
        func `public members are read, and hidden ones left out`() {
            let spelled = Source.Swift.declarations(in: Self.source).map(\.spelled)
            #expect(spelled.contains("Kit.Box.init(size:mode:)"))
            #expect(spelled.contains("Kit.Box.doubled"))
            #expect(spelled.contains("Kit.Mode.fast"))
            #expect(spelled.contains("top(_:)"))
            #expect(!spelled.contains("Kit.Box.hidden()"))
            #expect(!spelled.contains("Kit.Box.twice"))
            #expect(!spelled.contains("Kit.Internal.secret()"))
            #expect(spelled.contains("Kit.Mode.slow(_:)"))
        }

        @Test
        func `a declaration only Embedded Swift builds is not read`() {
            let source = """
                public struct Kit<Value> {
                    #if !hasFeature(Embedded)
                        public init(value: Value, flag: Bool) {}
                    #else
                        public init(value: Value) {}
                    #endif
                    #if hasFeature(Embedded)
                        public var embedded: Int { 0 }
                    #elseif os(Linux)
                        public var linux: Int { 0 }
                    #endif
                }
                """
            let spelled = Source.Swift.declarations(in: source).map(\.spelled)
            #expect(spelled.contains("Kit.init(value:flag:)"))
            #expect(!spelled.contains("Kit.init(value:)"))
            #expect(!spelled.contains("Kit.embedded"))
            #expect(spelled.contains("Kit.linux"))
        }

        @Test
        func `calls are written with values built outside the count`() {
            let plan = Source.Swift.plan(Source.Swift.declarations(in: Self.source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let values = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0) })
            let doubled = calls["Kit.Box.doubled"]
            #expect(doubled?.expected == 0)
            let receiver = doubled?.uses.first.flatMap { values[$0] }
            #expect(receiver?.type == "Kit.Box")
            #expect(receiver?.expression.hasPrefix("Kit.Box(size: Self.") == true)
            #expect(calls["Kit.Box.name(prefix:)"]?.expected == 1)
            #expect(calls["Kit.Box.make(_:)"]?.expression.hasPrefix("Kit.Box.make(Self.") == true)
            #expect(calls["top(_:)"]?.expression.hasPrefix("top(Self.") == true)
            #expect(calls["Kit.Shelf.init(label:)"] != nil)
            let shelf = calls["Kit.Shelf.count"]?.uses.first.flatMap { values[$0] }
            let boxes = shelf?.uses.first.flatMap { values[$0] }
            #expect(boxes?.type == "[Kit.Box]")
            let refused = Dictionary(uniqueKeysWithValues: plan.refusals.map { ($0.declaration, $0.reason) })
            #expect(refused["Kit.Box.grow()"] == nil)
            #expect(calls["Kit.Box.grow()"]?.expression == "copy.grow()")
            #expect(calls["Kit.Box.parse()"]?.expression.hasPrefix("try? Self.") == true)
            #expect(calls["Kit.Box.map(_:)"]?.expression.hasSuffix(".map(Self.value1) as Swift.Int)") == true)
            #expect(calls["Kit.Box.run(_:)"]?.expression.hasSuffix(".run({ })") == true)
        }

        @Test
        func `an initializer of a class expects one allocation, in its body or in an extension`() {
            let source = """
                public final class Box {
                    public init() {}
                }
                extension Box {
                    public convenience init(a: Int) { self.init() }
                }
                public struct Value {
                    public init() {}
                }
                extension Value {
                    public init(a: Int) {}
                }
                """
            var types = Source.Swift.types(in: source)
            types.declarations = []
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            let expected = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expected) })
            #expect(expected["Box.init()"] == 1)
            #expect(expected["Box.init(a:)"] == 1)
            #expect(expected["Value.init()"] == 0)
            #expect(expected["Value.init(a:)"] == 0)
        }

        @Test
        func `a value type's initializer and a property expect what the made value itself allocates`() {
            let source = """
                extension [UInt8] {
                    public init(zeros: Int) { self.init(repeating: 0, count: zeros) }
                }
                extension String {
                    public init(stars: Int) { self.init(repeating: "*", count: stars) }
                }
                public struct Value {
                    public init() {}
                    public var customMirror: Swift.Mirror { Swift.Mirror(self, children: [:]) }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let expected = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expected) })
            #expect(expected["[UInt8].init(zeros:)"] == 1)
            #expect(expected["String.init(stars:)"] == 1)
            #expect(expected["Value.init()"] == 0)
            #expect(expected["Value.customMirror"] == 4)
            #expect(plan.calls.contains { $0.test == "Value.customMirror makes at most 4 allocations" })
        }

        static let generic = """
            public enum Either<Left, Right> {
                case left(Left)
                case right(Right)
            }

            extension Either {
                public var isLeft: Bool { true }
                public func swapped() -> Either<Right, Left> { fatalError() }
            }

            extension Either where Left: BinaryInteger {
                public func sum() -> Left { 0 }
            }

            extension Collection where Element == UInt8 {
                public func checksum() -> UInt8 { 0 }
            }

            extension Swift.Array {
                public enum Builder {
                    public static func buildBlock() -> [Element] { [] }
                }
            }

            public struct Transform<Source, Failure: Swift::Error> {
                public init(_ body: @escaping (consuming Source) throws(Failure) -> Source) {}
                public func apply(_ source: consuming Source) throws(Failure) -> Source { source }
            }

            public func first<C: Collection>(of collection: C) -> C.Element? { nil }

            public func pick<T: StringProtocol, U>(_ text: T, or other: U) -> U where U: FloatingPoint { other }

            public func shaped<T: Kit.Shape>(_ value: T) -> Int { 0 }
            """

        @Test
        func `a generic parameter gets a standard type that meets its requirements`() {
            let source = Self.generic
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), shapes: Source.Swift.shapes(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expression) })
            let values = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0) })
            let refused = Dictionary(uniqueKeysWithValues: plan.refusals.map { ($0.declaration, $0.reason) })
            let receiver = plan.calls.first { $0.declaration == "Either.isLeft" }?.uses.first.flatMap { values[$0] }
            #expect(receiver?.type == "Either<Int, Int>")
            #expect(receiver?.expression.hasPrefix("Either<Int, Int>.left(Self.") == true)
            #expect(calls["Either.sum()"] != nil)
            #expect(calls["Collection.checksum()"]?.hasSuffix(".checksum()") == true)
            let bytes = plan.calls.first { $0.declaration == "Collection.checksum()" }?.uses.first.flatMap { values[$0] }
            #expect(bytes?.type == "Array<UInt8>")
            #expect(calls["Swift.Array.Builder.buildBlock()"] == "Swift.Array<Int>.Builder.buildBlock()")
            #expect(plan.calls.first { $0.declaration == "Swift.Array.Builder.buildBlock()" }?.expected == 1)
            #expect(calls["Transform.init(_:)"] == "Transform<Int, CancellationError>({ _ in Self.value1 })")
            #expect(calls["first(of:)"]?.hasPrefix("(first(of: Self.") == true)
            #expect(calls["first(of:)"]?.hasSuffix(" as Swift.Int?)") == true)
            #expect(calls["pick(_:or:)"]?.hasPrefix("(pick(Self.") == true)
            #expect(calls["pick(_:or:)"]?.hasSuffix(" as Swift.Double)") == true)
            #expect(refused["shaped(_:)"] == "no known type conforms to Kit.Shape")
        }

        @Test
        func `a generic result named inside its owner is written with its owner`() {
            let source = """
                public enum Kit {
                    public typealias Value<Scalar> = Tagged<Kit, Scalar>
                    public struct Item { public init() {} }
                    public static func value<Scalar>(_ scalar: Scalar) -> Value<Scalar> { fatalError() }
                    public static func item<Scalar>(_ scalar: Scalar) -> Item? { nil }
                    public static func whole<Scalar>(_ scalar: Scalar) -> Kit.Value<Scalar> { fatalError() }
                    public static func same<Item>(_ item: Item) -> Item { item }
                    public enum Inner {
                        public static func value<Scalar>(_ scalar: Scalar) -> [Value<Scalar>] { [] }
                    }
                }
                public struct Box<Element> {
                    public struct Index { public init() {} }
                    public static func index<Key>(_ key: Key) -> Index { Index() }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expression) })
            #expect(calls["Kit.value(_:)"]?.hasSuffix(" as Kit.Value<Swift.Int>)") == true)
            #expect(calls["Kit.item(_:)"]?.hasSuffix(" as Kit.Item?)") == true)
            #expect(calls["Kit.whole(_:)"]?.hasSuffix(" as Kit.Value<Swift.Int>)") == true)
            #expect(calls["Kit.same(_:)"]?.hasSuffix(" as Swift.Int)") == true)
            #expect(calls["Kit.Inner.value(_:)"]?.hasSuffix(" as [Kit.Value<Swift.Int>])") == true)
            #expect(calls["Box.index(_:)"]?.hasSuffix(" as Box<Swift.Int>.Index)") == true)
        }

        @Test
        func `overloads that differ only by their result are each called with the result they give`() {
            let source = """
                public struct Users {
                    public struct Item { public init() {} }
                    public struct ItemStep { public init() {} }
                    public init() {}
                    public func callAsFunction(_ username: String) -> Item { Item() }
                    public func callAsFunction(_ userId: String) -> ItemStep { ItemStep() }
                    public func find(_ name: String) -> Int? { nil }
                    public func find(_ name: String) throws {}
                    public func seek(_ name: String) -> Int { 0 }
                    public func seek(_ name: String) -> () {}
                    public subscript(_ name: String) -> Item { Item() }
                    public subscript(_ name: String) -> ItemStep { ItemStep() }
                    public func only(_ name: String) -> Item { Item() }
                }
                """
            let declarations = Source.Swift.declarations(in: source)
            let plan = Source.Swift.plan(declarations, types: Source.Swift.types(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let item = calls["Users.callAsFunction(_: String) -> Item"]
            let step = calls["Users.callAsFunction(_: String) -> ItemStep"]
            #expect(item?.expression.hasSuffix(" as Users.Item)") == true)
            #expect(step?.expression.hasSuffix(" as Users.ItemStep)") == true)
            #expect(item?.identity != step?.identity)
            #expect(calls["Users.find(_: String) -> Int?"]?.expression.hasSuffix(" as Swift.Int?)") == true)
            #expect(calls["Users.find(_: String) -> Void"]?.expression.hasSuffix(" as Swift.Void?)") == true)
            #expect(calls["Users.seek(_: String) -> Void"] != nil)
            #expect(calls["Users.subscript(_: String) -> Item"]?.expression.hasSuffix(" as Users.Item)") == true)
            #expect(calls["Users.subscript(_: String) -> ItemStep"]?.expression.hasSuffix(" as Users.ItemStep)") == true)
            #expect(calls["Users.only(_:)"]?.expression.contains(" as ") == false)
            #expect(plan.refusals.isEmpty)
        }

        @Test
        func `a parameter typed by a typealias takes a value of the type it names`() {
            let source = """
                public struct Box<Element> {
                    public init(_ element: Element) {}
                }

                public enum Kit {
                    public typealias Name = Swift.String
                    public typealias Parcel = Box<Int>
                    public enum Space {}
                    public typealias Room = Kit.Space
                }

                extension Kit.Space {
                    public struct Point: Sendable {
                        public init() {}
                    }
                }

                extension Kit {
                    public static func name(_ name: Name) -> Int { 0 }
                    public static func parcel(_ parcel: Kit.Parcel) -> Int { 0 }
                    public static func point(_ point: Kit.Room.Point) -> Int { 0 }
                    public static func selected(_ name: Other::Name) -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let calls = Swift.Set(plan.calls.map(\.declaration))
            #expect(calls.isSuperset(of: ["Kit.name(_:)", "Kit.parcel(_:)", "Kit.point(_:)"]))
            #expect(plan.values.contains { $0.type == "Kit.Parcel" })
            #expect(plan.refusals.map(\.reason) == ["no value for a parameter of type Other::Name"])
        }

        @Test
        func `a constraint that a nested associated type is the parameter itself leaves the conformer usable`() {
            let source = """
                public protocol Stored {
                    associatedtype Storage
                }
                extension Int: Stored {
                    public struct Storage {
                        public typealias Value = Int
                    }
                }
                public struct Slot<Value: Stored> where Value.Storage.Value == Value {
                    public init(_ value: Value) {}
                    public func take() -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.map(\.declaration).contains("Slot.take()"))
            #expect(plan.refusals.isEmpty)
        }

        @Test
        func `an ordering that the compiler requires to be constant is written in the call`() {
            let source = """
                public struct LoadOrdering {
                    public static var relaxed: Self { Self() }
                }
                public enum Cell {
                    @_semantics("atomics.requires_constant_orderings")
                    public static func load(ordering: LoadOrdering) -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let call = plan.calls.first { $0.declaration == "Cell.load(ordering:)" }
            #expect(call?.expression.contains("LoadOrdering.relaxed)") == true)
        }

        @Test
        func `values of the standard library's types are built from literals`() {
            let source = """
                public func take(
                    _ a: Set<Int>,
                    _ b: [String: Int],
                    _ c: Range<Int>,
                    _ d: ClosedRange<Double>,
                    _ e: Result<String, Never>,
                    _ f: Bool?,
                    _ g: Swift.Dictionary<Int, [UInt8]>,
                    _ h: Int.Type,
                    _ i: Void,
                    _ j: (Int, String),
                    _ k: (first: Bool, second: Int)
                ) -> Int { 0 }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let expressions = Dictionary(plan.values.map { ($0.type, $0.expression) }, uniquingKeysWith: { first, _ in first })
            #expect(plan.calls.map(\.declaration) == ["take(_:_:_:_:_:_:_:_:_:_:_:)"])
            #expect(expressions["(Int, String)"]?.hasPrefix("(Self.") == true)
            #expect(expressions["(first: Bool, second: Int)"]?.hasPrefix("(first: Self.") == true)
            #expect(expressions["Set<Int>"]?.hasPrefix("[Self.") == true)
            #expect(expressions["[String: Int]"]?.contains(": Self.") == true)
            #expect(expressions["Range<Int>"]?.contains("..<") == true)
            #expect(expressions["ClosedRange<Double>"]?.contains("...") == true)
            #expect(expressions["Result<String, Never>"]?.hasPrefix(".success(Self.") == true)
            #expect(expressions["Int.Type"] == "Int.self")
            #expect(expressions["Void"] == "()")
        }

        @Test
        func `a parameter that takes a function gets a closure that captures nothing`() {
            let source = """
                public enum Kit {
                    public static func keep(_ body: @escaping @Sendable (Int, String) throws -> Bool) -> Int { 0 }
                    public static func each(_ body: () -> Void) -> Int { 0 }
                    public static func maybe(_ body: ((Int) -> Int)?) -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expression) })
            #expect(calls["Kit.keep(_:)"]?.hasPrefix("Kit.keep({ _, _ in Self.") == true)
            #expect(calls["Kit.each(_:)"] == "Kit.each({ })")
            #expect(calls["Kit.maybe(_:)"]?.hasPrefix("Kit.maybe({ _ in Self.") == true)
        }

        @Test
        func `an array conforms to a package's protocol only with an element that does`() {
            let source = """
                public protocol View {}
                extension View { public func pressed(_ on: Bool) -> Int { 1 } }
                extension Array: View where Element: View {}
                public struct Leaf: View { public init() {} }
                public struct Box<Content: View> { public init(_ content: Content) {} }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(!plan.values.contains { $0.type.contains("Int]") || $0.type.contains("Array<Int>") })
            #expect(plan.values.contains { $0.type == "Leaf" })
            #expect(plan.calls.contains { $0.declaration == "Box.init(_:)" && $0.expression.contains("Box<Leaf>") })
        }

        @Test
        func `a type named with a module selector is one type, and a package's Error is not the protocol`() {
            let source = """
                public struct Error: Swift::Error {
                    public let code: Code
                    public init(code: Code) { self.code = code }
                }

                extension Error::Error {
                    public enum Code: Sendable {
                        case posix(Int32)
                    }
                }

                extension Error.Code {
                    public var isPosix: Bool { true }
                }

                extension Error::Error {
                    public var described: Swift::String { "" }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), shapes: Source.Swift.shapes(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expression) })
            let values = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0) })
            #expect(plan.refusals.isEmpty)
            #expect(calls["Error.Code.isPosix"] != nil)
            let receiver = plan.calls.first { $0.declaration == "Error::Error.described" }?.uses.first.flatMap { values[$0] }
            #expect(receiver?.expression.hasPrefix("Error::Error(code: Self.") == true)
            let code = receiver?.uses.first.flatMap { values[$0] }
            #expect(code?.expression.hasPrefix("Error::Error.Code.posix(Self.") == true)
        }

        @Test
        func `a tuple expects each new collection it returns, an optional or a Result what it holds`() {
            let source = """
                public enum Shapes {
                    public static func all() -> Result<[Int], Never> { .success([]) }
                    public static func one() -> Swift.Result<Int, Never> { .success(0) }
                    public static func split() -> (satisfying: Set<Int>, failing: Set<Int>) { ([], []) }
                    public static func named() -> (String, Int) { ("", 0) }
                    public static func some() -> [Int]? { nil }
                    public static func text() -> Optional<String> { nil }
                    public static func pair() -> (first: (Int) -> Int, second: [Int]) { ({ $0 }, []) }
                    public static func unreachable(first: Never) -> [Int] {}
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let expected = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expected) })
            #expect(expected["Shapes.all()"] == 1)
            #expect(expected["Shapes.one()"] == 0)
            #expect(expected["Shapes.split()"] == 2)
            #expect(expected["Shapes.named()"] == 1)
            #expect(expected["Shapes.some()"] == 1)
            #expect(expected["Shapes.text()"] == 1)
            #expect(expected["Shapes.pair()"] == 1)
            #expect(!Source.Swift.declarations(in: source).map(\.spelled).contains("Shapes.unreachable(first:)"))
        }

        @Test
        func `a list in a collection may be stored too`() {
            let source = """
                public enum Shapes {
                    public static func lists() -> [String: [Int]] { [:] }
                    public static func names() -> [String: String] { [:] }
                    public static func rows() -> [[Int]] { [] }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let expected = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expected) })
            #expect(expected == ["Shapes.lists()": 2, "Shapes.names()": 1, "Shapes.rows()": 2])
        }

        @Test
        func `an array a call writes into has its own room before the count`() {
            let source = """
                public struct Writer: Hashable {
                    public init() {}
                    public func write(_ value: Int, into buffer: inout [UInt8]) {}
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            let call = plan.calls.first { $0.declaration == "Writer.write(_:into:)" }
            #expect(call?.setup.count == 1)
            #expect(call?.setup.first?.hasSuffix("; argument1.reserveCapacity(4096)") == true)
        }

        @Test
        func `a nested type is no literal because a root type of its name is one`() {
            let source = """
                public struct Path: ExpressibleByStringLiteral {
                    public init(stringLiteral value: String) {}
                }
                public enum Vendor {}
                extension Vendor {
                    public struct Path {
                        public init(_ api: any Unknown) {}
                    }
                }
                extension Vendor.Path {
                    public var count: Int { 0 }
                }
                extension Path {
                    public var count: Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            #expect(plan.calls.contains { $0.declaration == "Path.count" })
            #expect(!plan.calls.contains { $0.declaration == "Vendor.Path.count" })
            #expect(plan.refusals.contains { $0.declaration == "Vendor.Path.count" })
        }

        @Test
        func `two declarations with one call are told apart, or listed with the other`() {
            let source = """
                public struct Lazy<Value> {
                    public init(_ build: @escaping @autoclosure () -> Value) {}
                    public init(_ build: @escaping () -> Value) {}
                }
                extension Swift.BidirectionalCollection where Element: Hashable {
                    public func trimmed(_ set: Set<Element>) -> SubSequence { self[...] }
                }
                extension Swift.Collection where Element: Hashable {
                    public func trimmed(_ set: Set<Element>) -> SubSequence { self[...] }
                }
                public enum Either<Left: ~Escapable, Right> {
                    case left(Right)
                }
                extension Either {
                    public var other: Right? { nil }
                }
                extension Either where Left: Copyable & ~Escapable {
                    public var other: Right? { nil }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let overloads = plan.calls.filter { $0.declaration.hasPrefix("Lazy.init(_: ") }
            #expect(Swift.Set(overloads.map(\.declaration)) == ["Lazy.init(_: Value)", "Lazy.init(_: () -> Value)"])
            let lazy = overloads.map(\.expression)
            #expect(lazy.count == 2)
            #expect(lazy.contains { $0.hasPrefix("Lazy<Int>(Self.") })
            #expect(lazy.contains { $0.hasPrefix("Lazy<Int>({ Self.") })
            let collection = plan.calls.first { $0.declaration == "Swift.Collection.trimmed(_:)" }
            let receiver = collection?.uses.first.flatMap { name in plan.values.first { $0.name == name } }
            #expect(receiver?.type == "Set<Int>")
            let refused = plan.refusals.filter { $0.declaration.hasPrefix("Either.other") }
            #expect(refused.map(\.declaration) == ["Either.other where Left: Copyable"])
            #expect(refused.map(\.reason) == ["its call is the same as another declaration's, and no standard type tells them apart"])
            #expect(refused.map(\.detail) == ["Either.other"])
        }

        @Test
        func `a generic parameter constrained to the package's own protocol gets a type of the package that conforms`() {
            let source = """
                public enum Logic {
                    public protocol `Protocol` { static var unknown: Self { get } }
                    public static func not<T: `Protocol`>(_ value: T) -> T { value }
                    public static func both<T: Logic.`Protocol` & Sendable>(_ a: T, _ b: T) -> T { a }
                    public static func make<T: Maker>(_ maker: T) -> Int { 0 }
                }
                extension Swift::Optional: Logic.`Protocol` where Wrapped == Bool {
                    public static var unknown: Self { nil }
                }
                public protocol Maker {}
                public protocol Fancy: Maker {}
                public struct Plant: Fancy {
                    public init() {}
                }
                extension Logic.`Protocol` {
                    public var known: Bool { true }
                }
                public enum Seek {}
                extension Seek { public typealias `Protocol` = _SeekProtocol }
                public protocol _SeekProtocol {}
                extension Swift.String: Seek.`Protocol` {}
                public func seek<T: Seek.`Protocol`>(_ value: T) -> Int { 0 }
                public protocol Initiable { init() }
                extension Swift::Array: Initiable {}
                public func fresh<T: Initiable>(_ type: T.Type) -> Int { 0 }
                public protocol Making<Element> { associatedtype Element }
                public struct Witness<Element>: Making {
                    public init(make: @escaping () -> Element) {}
                    public init<Source: Making>(source: Source) where Source.Element == Element {}
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0.expression) })
            #expect(calls["Logic.not(_:)"]?.hasSuffix(" as Swift.Optional<Swift.Bool>)") == true)
            #expect(calls["Logic.both(_:_:)"]?.hasSuffix(" as Swift.Optional<Swift.Bool>)") == true)
            #expect(calls["Logic.make(_:)"]?.hasPrefix("(Logic.make(Self.") == true)
            #expect(calls["Logic.`Protocol`.known"] != nil)
            #expect(calls["seek(_:)"]?.hasPrefix("(seek(Self.") == true)
            let argument = plan.calls.first { $0.declaration == "seek(_:)" }?.uses.first.flatMap { name in plan.values.first { $0.name == name } }
            #expect(argument?.type == "String")
            #expect(calls["fresh(_:)"]?.contains("fresh(Self.") == true)
            let type = plan.calls.first { $0.declaration == "fresh(_:)" }?.uses.first.flatMap { name in plan.values.first { $0.name == name } }
            #expect(type?.expression == "Array<Int>.self")
            #expect(calls["Witness.init(source:)"]?.contains("Witness<Int>(source: Self.") == true)
            #expect(plan.refusals.isEmpty)
        }

        private static func calls(_ source: String) -> [String: String] {
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            return Dictionary(plan.calls.map { ($0.declaration, $0.expression) }) { first, _ in first }
        }

        @Test
        func `a type written in the Swift module is not taken for one the package nests`() {
            let calls = Self.calls(
                """
                public enum Web { public struct String { public init() {} } }
                public enum Sheet { public struct String {} }
                extension Web {
                    public struct Ident {
                        public init(_ value: Swift.String) {}
                        public static func make(_ value: Swift.String) -> Int { 0 }
                    }
                }
                """
            )
            #expect(calls["Web.Ident.make(_:)"]?.contains("Web.Swift") == false)
            #expect(calls["Web.Ident.init(_:)"]?.contains("Web.Swift") == false)
        }

        @Test
        func `a case whose name a protocol's static property also has is not used to make a value`() {
            let source = """
                public protocol Global {}
                extension Global { public static var initial: Self { fatalError() } }
                public enum Flex: Global {
                    case initial
                    case auto
                }
                public func read(_ value: Flex) -> Int { 0 }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.values.contains { $0.expression == "Flex.auto" })
            #expect(!plan.values.contains { $0.expression == "Flex.initial" })
        }

        @Test
        func `a defaulted argument without a label is passed when an unlabeled one follows`() {
            let calls = Self.calls(
                """
                public enum Sheet {
                    public static func layer(_ name: Int = 0, _ rules: () -> Int) -> Int { 0 }
                }
                """
            )
            #expect(calls["Sheet.layer(_:_:)"]?.contains("layer(Self.") == true)
        }

        @Test
        func `an overload whose required arguments read as another's passes a defaulted one of its own`() {
            let calls = Self.calls(
                """
                public struct Frame {
                    public init() {}
                    public func margin(block: Int? = nil, inline: Int? = nil) -> Int { 0 }
                    public func margin(start: Int? = nil, end: Int? = nil) -> Int { 0 }
                }
                """
            )
            #expect(calls["Frame.margin(block:inline:)"]?.contains("margin(block: ") == true)
            #expect(calls["Frame.margin(start:end:)"]?.contains("margin(start: ") == true)
        }

        @Test
        func `an overload with no label of its own passes the defaulted ones that tell it from each rival`() {
            let calls = Self.calls(
                """
                public struct Frame {
                    public init() {}
                    public func inset(top: Int? = nil, horizontal: Int? = nil) -> Int { 0 }
                    public func inset(top: Int? = nil, leading: Int? = nil) -> Int { 0 }
                    public func inset(vertical: Int? = nil, horizontal: Int? = nil) -> Int { 0 }
                }
                """
            )
            let call = calls["Frame.inset(top:horizontal:)"]
            #expect(call?.contains("inset(top: ") == true)
            #expect(call?.contains(", horizontal: ") == true)
        }

        @Test
        func `a member of a standard protocol extended for one element is called on a collection of it`() {
            let calls = Self.calls(
                """
                extension RangeReplaceableCollection<UInt8> {
                    public init(flag: Bool) { self.init() }
                }
                """
            )
            #expect(calls["RangeReplaceableCollection<UInt8>.init(flag:)"]?.contains("Array<UInt8>(flag: ") == true)
        }

        @Test
        func `a defaulted closure that answers an optional of a generic parameter is passed`() {
            let calls = Self.calls(
                """
                public struct Box<Content> {
                    public init(tag: Int, content: () -> Content? = { Never?.none }) {}
                }
                """
            )
            #expect(calls.values.contains { $0.contains("content: {") })
        }

        @Test
        func `a value of a dependency's type is made by an initializer no trait gates`() {
            let dependency = """
                public struct Address {
                    #if Coder
                        public init(scheme: Int) {}
                    #endif
                    public init(unchecked value: String) {}
                }
                """
            var types = Source.Swift.types(in: "")
            types.merge(.known(in: dependency, module: "Web", traits: ["Coder"]))
            let plan = Source.Swift.plan(Source.Swift.declarations(in: "public func read(_ address: Address) -> Int { 0 }"), types: types)
            #expect(plan.values.contains { $0.expression.hasPrefix("Address(unchecked: ") })
            #expect(!plan.values.contains { $0.expression.hasPrefix("Address(scheme: ") })
        }

        @Test
        func `a protocol written with its primary associated types is matched with them`() {
            let calls = Self.calls(
                """
                public protocol Feed<Element, Failure> { associatedtype Element; associatedtype Failure: Error }
                public struct Bytes: Feed {
                    public typealias Element = UInt8
                    public typealias Failure = Never
                    public init() {}
                }
                public func read<Input: Feed<UInt8, Never>>(_ input: Input) -> Int { 0 }
                public func count<Items: Sequence<UInt8>>(_ items: Items) -> Int { 0 }
                """
            )
            #expect(calls["read(_:)"]?.hasPrefix("(read(Self.") == true)
            #expect(calls["count(_:)"]?.hasPrefix("(count(Self.") == true)
        }

        @Test
        func `a conforming type's typealias answers a same-type requirement on its associated type`() {
            let calls = Self.calls(
                """
                public protocol Carrier { associatedtype Underlying }
                public struct Code: Carrier { public init() {} }
                extension Code { public typealias Underlying = UInt8 }
                extension Carrier where Underlying == UInt8 { public var byte: UInt8 { 0 } }
                """
            )
            #expect(calls["Carrier.byte"] != nil)
        }

        @Test
        func `a generic type that conforms takes the element the requirement names`() {
            let source = """
                public protocol Feed<Element> { associatedtype Element }
                public struct Byte: Equatable { public init() {} }
                extension Swift::ArraySlice: Feed where Element: Equatable {}
                public func read<Input: Feed>(_ input: Input) -> Int where Input.Element == Byte { 0 }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let read = plan.calls.first { $0.declaration == "read(_:)" }
            let argument = read?.uses.first.flatMap { name in plan.values.first { $0.name == name } }
            #expect(argument?.type == "ArraySlice<Byte>")
        }

        @Test
        func `a receiver generic over a conforming type is built, and its members are called`() {
            let calls = Self.calls(
                """
                public protocol Feed<Element> { associatedtype Element }
                public struct Byte: Equatable { public init() {} }
                extension Swift::ArraySlice: Feed where Element: Equatable {}
                public struct Coder<Input: Feed<Byte> & Sendable> {
                    public init() {}
                    public func parse() -> Int { 0 }
                }
                """
            )
            #expect(calls["Coder.init()"] == "Coder<ArraySlice<Byte>>()")
            #expect(calls["Coder.parse()"] != nil)
        }

        @Test
        func `a value generic of a type is given a number, not read as a protocol`() {
            let calls = Self.calls(
                """
                public struct Inline<let count: Int> {
                    public init() {}
                    public func length() -> Int { count }
                }
                """
            )
            #expect(calls["Inline.init()"] == "Inline<2>()")
            #expect(calls["Inline.length()"] != nil)
        }

        @Test
        func `a type named with its module is not a nested type that ends in the same name`() {
            let source = """
                public enum Git { public struct Path { public init() {} } }
                extension Git { public static func paths(at directory: Path::Path) -> Int { 0 } }
                """
            var types = Source.Swift.types(in: source)
            types.merge(.known(in: "public struct Path { public init() {} }", module: "Path"))
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            let argument = plan.calls.first { $0.declaration == "Git.paths(at:)" }?.uses.first.flatMap { name in plan.values.first { $0.name == name } }
            #expect(argument?.type == "Path::Path")
            #expect(plan.imports == ["Path"])
            #expect(!Source.Swift.plan(Source.Swift.declarations(in: source)).calls.contains { $0.declaration == "Git.paths(at:)" })
        }

        @Test
        func `a value that another module's extension offers imports that module`() {
            let source = """
                public struct Color { public init(_ value: Int) {} }
                extension Color { public var value: Int { 0 } }
                """
            var types = Source.Swift.types(in: source)
            types.merge(.known(in: "extension Color { public static let gray: Color = Color(1) }", module: "Theme"))
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.values.contains { $0.expression == "Color.gray" } == plan.imports.contains("Theme"))
            #expect(plan.calls.contains { $0.declaration == "Color.value" })
        }

        @Test
        func `a call whose result a count cannot keep is listed, not written`() {
            let source = """
                public struct View: ~Copyable, ~Escapable {
                    public init() {}
                }
                public struct Box {
                    public init() {}
                    public var view: Int { mutating _read { yield 0 } }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.map(\.declaration) == ["Box.init()"])
            #expect(Set(plan.refusals.map(\.declaration)) == ["View.init()", "Box.view"])
        }

        @Test
        func `subscripts and operators are counted, actor members listed, and macros left out`() {
            let source = """
                public struct Grid: Sendable {
                    public init() {}
                    public subscript(row: Int) -> Int { 0 }
                    public subscript(at index: Int) -> Int { 0 }
                    public static func + (lhs: Grid, rhs: Grid) -> Grid { lhs }
                    public static func += (lhs: inout Grid, rhs: Grid) {}
                    public static prefix func - (operand: Grid) -> Grid { operand }
                }
                public postfix func % (value: Double) -> Int { 0 }
                public actor Store {
                    public init() {}
                    public func read() -> Int { 0 }
                    public nonisolated func name() -> String { "" }
                }
                @freestanding(expression)
                public macro Splat(_ value: Int) -> Int = #externalMacro(module: "M", type: "S")
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let refused = Dictionary(uniqueKeysWithValues: plan.refusals.map { ($0.declaration, $0.reason) })
            #expect(calls["Grid.subscript(_:)"]?.expression.hasSuffix("[Self.value1]") == true)
            #expect(calls["Grid.subscript(at:)"]?.expression.hasSuffix("[at: Self.value1]") == true)
            #expect(calls["Grid.+(_:_:)"]?.expression.hasPrefix("(Self.") == true)
            #expect(calls["Grid.+=(_:_:)"]?.expression.hasPrefix("(argument1 += Self.") == true)
            #expect(calls["Grid.prefix -(_:)"]?.expression.hasPrefix("(-Self.") == true)
            #expect(calls["postfix %(_:)"]?.expression.hasSuffix("%)") == true)
            #expect(calls["Store.init()"]?.expected == 1)
            #expect(calls["Store.name()"] != nil)
            #expect(refused["Store.read()"] == "a member isolated to an actor, called with await")
            #expect(calls["Splat(_:)"] == nil)
            #expect(refused["Splat(_:)"] == nil)
        }

        @Test
        func `an actor's member declared in an extension is listed to be counted by hand`() {
            let types = """
                public enum Store {}
                extension Store {
                    public actor Memory {
                        public init() {}
                    }
                }
                """
            let members = """
                extension Store.Memory {
                    public func token() -> Int { 0 }
                    public var count: Int { 0 }
                    public nonisolated func name() -> Int { 0 }
                }
                """
            var read = Source.Swift.types(in: types)
            read.merge(Source.Swift.types(in: members))
            let declarations = Source.Swift.declarations(in: types) + Source.Swift.declarations(in: members)
            let plan = Source.Swift.plan(declarations, types: read)
            let refused = Dictionary(uniqueKeysWithValues: plan.refusals.map { ($0.declaration, $0.reason) })
            #expect(refused["Store.Memory.token()"] == "a member isolated to an actor, called with await")
            #expect(refused["Store.Memory.count"] == "a member isolated to an actor, called with await")
            #expect(Set(plan.calls.map(\.declaration)) == ["Store.Memory.init()", "Store.Memory.name()"])
        }

        @Test
        func `a generic parameter meets what the generic type it is written into requires`() {
            let source = """
                public enum Store {}
                extension Store {
                    public protocol `Protocol`: Sendable {}
                    public struct Memory: Store.`Protocol` { public init() {} }
                    public struct Credential<Kept: Store.`Protocol`>: Sendable { public init(_ kept: Kept) {} }
                }
                public struct Client: Sendable {
                    public init() {}
                    public func authorized<S>(by credential: Store.Credential<S>) -> Client { self }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let call = plan.calls.first { $0.declaration == "Client.authorized(by:)" }
            #expect(call != nil)
            #expect(plan.values.map(\.type).contains("Store.Credential<Store.Memory>"))
        }

        @Test
        func `a static property of an extension that gives the generic arguments is a value of that type only`() {
            let source = """
                public struct Box<A> {
                    public let value: A
                    public init(value: A) { self.value = value }
                }
                extension Box<String> {
                    public static let word: Self = .init(value: "word")
                }
                public func size(of box: Box<Int>) -> Int { box.value }
                public func length(of box: Box<String>) -> Int { box.value.count }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let ints = plan.values.filter { $0.type.hasPrefix("Box<") && $0.type.contains("Int") }
            #expect(!ints.isEmpty)
            #expect(!ints.contains { $0.expression.hasSuffix(".word") })
            #expect(plan.values.contains { $0.type.contains("String") && $0.expression.hasSuffix(".word") })
            #expect(plan.calls.contains { $0.declaration == "size(of:)" })
        }

        @Test
        func `a declaration that returns or holds Never is absent, not listed as not counted`() {
            let source = """
                extension Kit {
                    public static func main() -> Never { fatalError() }
                    public static func main(arguments: [String]) -> Swift.Never { fatalError() }
                    public var body: Never { fatalError() }
                    public func run() -> Int { 0 }
                }
                """
            let spelled = Source.Swift.declarations(in: source).map(\.spelled)
            #expect(spelled == ["Kit.run()"])
        }

        @Test
        func `a package's own type with a standard name is counted as its own, and a span is counted by hand`() {
            let source = """
                public struct String: ~Copyable {
                    public init(ascii: StaticString) {}
                    public var count: Int { 0 }
                    public var span: Swift.Span<UInt8> { fatalError() }
                }
                """
            var types = Source.Swift.types(in: source)
            types.shadowing = Source.Swift.Types.shadowing(in: source, module: "Kit")
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.values.map(\.type) == ["StaticString", "Kit::String"])
            #expect(Source.Swift.qualified("Kit::String") == "Kit::String")
            #expect(plan.calls.map(\.declaration).sorted() == ["String.count", "String.init(ascii:)"])
            #expect(plan.refusals.map(\.declaration) == ["String.span"])
            #expect(plan.refusals.map(\.reason) == ["returns a nonescapable value, which a count cannot keep"])
        }

        @Test
        func `a type extended without its module is written with it when the module's type has a standard name`() {
            let source = """
                public struct Error: Swift.Error {}
                extension Error::Error {
                    public enum Code { case posix(Int32) }
                }
                extension Error.Code {
                    public static func of(_ value: Int32) -> Error.Code { .posix(value) }
                }
                """
            var types = Source.Swift.types(in: source)
            types.shadowing = Source.Swift.Types.shadowing(in: source, module: "Error")
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.map(\.expression) == ["Error::Error.Code.of(Self.value1)"])
            #expect(plan.calls.map(\.declaration) == ["Error.Code.of(_:)"])
        }

        @Test
        func `a tagged value of a package's own String is built by its initializer, not from a literal`() {
            let source = """
                public struct Tagged<Tag: ~Copyable, Underlying: ~Copyable> {}
                public struct String: ~Copyable {}
                extension Tagged where Underlying == String, Tag: ~Copyable {
                    public init(ascii: StaticString) { fatalError() }
                    public var count: Int { 0 }
                }
                """
            var types = Source.Swift.types(in: source)
            types.shadowing = Source.Swift.Types.shadowing(in: source, module: "Kit")
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.values.map(\.type) == ["StaticString", "Tagged<Int, Kit::String>"])
            #expect(plan.values.map(\.expression).last == "Tagged<Int, Kit::String>(ascii: Self.value1)")
        }

        @Test
        func `an alias to a type of its own name in another module ends`() {
            let source = """
                public enum ISO { public enum `9899` {} }
                extension ISO.`9899` {
                    public struct String {
                        public typealias Borrowed = String::String.Borrowed
                        public func copy<T: Borrowed>(_ value: T) -> Int { 0 }
                    }
                }
                extension ISO.`9899`.String: Borrowed {}
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.map(\.declaration) + plan.refusals.map(\.declaration) == ["ISO.`9899`.String.copy(_:)"])
        }

        @Test
        func `a declaration keeps the platform condition it is declared under`() {
            let source = """
                #if canImport(SwiftUI)
                    extension Kit {
                        public func view() -> Int { 0 }
                        #if os(macOS) || os(iOS)
                            public func apple() -> Int { 0 }
                        #else
                            public func other() -> Int { 0 }
                        #endif
                    }
                #endif
                extension Kit {
                    #if Coder
                        public func coded() -> Int { 0 }
                    #elseif os(Linux)
                        public func linux() -> Int { 0 }
                    #endif
                    public func everywhere() -> Int { 0 }
                }
                """
            let conditions = Dictionary(
                Source.Swift.declarations(in: source).map { ($0.spelled, $0.condition) },
                uniquingKeysWith: { first, _ in first }
            )
            #expect(conditions["Kit.view()"] == "(canImport(SwiftUI))")
            #expect(conditions["Kit.apple()"] == "(canImport(SwiftUI)) && (os(macOS) || os(iOS))")
            #expect(conditions["Kit.other()"] == "(canImport(SwiftUI)) && !(os(macOS) || os(iOS))")
            #expect(conditions["Kit.coded()"] == .some(nil))
            #expect(conditions["Kit.linux()"] == "(os(Linux))")
            #expect(conditions["Kit.everywhere()"] == .some(nil))
        }

        @Test
        func `overloads that differ only by their where clause are named and recorded with it`() {
            let source = """
                extension Kit where S: ~Copyable {
                    public func drop(_ count: Int) where S == Ring {}
                    public func drop(_ count: Int) where S == Ring.Bounded {}
                    public func take() -> Int { 0 }
                }
                """
            let declarations = Source.Swift.declarations(in: source)
            let names = Source.Swift.Declaration.Names(declarations)
            #expect(
                declarations.map(names.name(of:))
                    == ["Kit.drop(_: Int) where S == Ring", "Kit.drop(_: Int) where S == Ring.Bounded", "Kit.take()"]
            )
            #expect(
                Source.Swift.entries(recorded: ["Kit.drop(_: Int) where S == Ring.Bounded", "Kit.drop(_:)", "Kit.take()"], in: declarations)
                    == [
                        "Kit.drop(_: Int) where S == Ring.Bounded": "Kit.drop(_: Int) where S == Ring.Bounded",
                        "Kit.drop(_:)": "Kit.drop(_:)",
                        "Kit.take()": "Kit.take()",
                    ]
            )
        }

        @Test
        func `a condition a compiler decides is not held or excluded without one`() {
            #expect(Source.Swift.Declaration.holds("(!(true))") == false)
            #expect(Source.Swift.Declaration.holds("(true) && (os(Linux))") == nil)
            #expect(Source.Swift.Declaration.holds("(false || SHADER) && !(true)") == false)
            #expect(Source.Swift.Declaration.holds("(true) || canImport(SwiftUI)") == true)
        }

        @Test
        func `a condition names only the platform when it is made of platform tests`() {
            #expect(Source.Swift.Declaration.isPlatform("canImport(SwiftUI)"))
            #expect(Source.Swift.Declaration.isPlatform("os(macOS) || (os(Linux) && !arch(arm64))"))
            #expect(!Source.Swift.Declaration.isPlatform("Coder"))
            #expect(!Source.Swift.Declaration.isPlatform("Kernel && os(Windows)"))
            #expect(!Source.Swift.Declaration.isPlatform("hasFeature(Embedded)"))
            #expect(!Source.Swift.Declaration.isPlatform("compiler(>=6.4)"))
            #expect(!Source.Swift.Declaration.isPlatform("!()"))
        }

        @Test
        func `the fleet's atoms and a Tagged over a literal type are made from their literals`() {
            let source = """
                public func cardinal(_ count: Cardinal) -> Int { 0 }
                public func ordinal(_ index: Ordinal_Primitives::Ordinal) -> Int { 0 }
                public func bytes(_ bytes: [Byte]) -> Int { 0 }
                public func codes(_ codes: Array<ASCII.Code>) -> Int { 0 }
                public func tagged(_ count: Tagged<Kit, Cardinal>) -> Int { 0 }
                public func tagged(index: Tagged<Kit, Int>) -> Int { 0 }
                public func ratio(_ value: Rational) -> Int { 0 }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), vocabulary: .sample)
            #expect(plan.refusals.isEmpty, "\(plan.refusals)")
            #expect(plan.calls.count == 7)
            #expect(plan.values.contains { $0.type == "Cardinal" && $0.expression == "1" })
            #expect(plan.values.contains { $0.type == "Byte" && $0.expression == "Byte(bitPattern: 1)" })
            #expect(plan.values.contains { $0.type == "ASCII.Code" && $0.expression == "65" })
            #expect(plan.values.contains { $0.type == "Tagged<Kit, Cardinal>" && $0.expression == "1" })
            #expect(Source.Swift.Vocabulary.sample.atom("Tagged<Kit, Void>") == nil)
        }

        @Test
        func `a same-type requirement that names a later generic parameter waits for its concrete type`() {
            let source = """
                public struct Pair<First, Second> {}
                public struct Iso<Source, Focus> {
                    public init() {}
                }
                extension Iso {
                    public static func unit() -> Self where Source == Pair<Void, Focus> { .init() }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), shapes: Source.Swift.shapes(in: source))
            let unit = plan.calls.first { $0.declaration.hasSuffix("unit()") }
            #expect(unit != nil, "\(plan.refusals)")
            #expect(unit?.expression.contains("Focus") == false, "\(unit?.expression ?? "")")
        }

        @Test
        func `a variadic parameter is given one value`() {
            let plan = Source.Swift.plan(Source.Swift.declarations(in: "public func sum(_ values: Int..., scale: Int) -> Int { 0 }"))
            #expect(plan.refusals.isEmpty)
            #expect(plan.calls.first?.expression.hasPrefix("sum(Self.value1, scale: Self.value1)") == true, "\(plan.calls)")
            #expect(Source.Swift.Plan.Refusal.same.hasPrefix("its call is the same as another declaration's"))
        }

        static let boxed = """
            public enum Kit {
                public protocol Feed: Sendable {}
                public struct Bytes: Feed { public init() {} }
                public struct Wrapper: Feed { public init(_ feed: any Feed) {} }
                public static func take(_ bytes: some Sequence<UInt8> & Sendable) -> Int { 0 }
                public static func read(_ feed: some Feed) {}
                public static func peek(_ feed: (some Feed)?) {}
                public static func keep(_ feed: any Feed, or other: (any Error)?) {}
                public static func made() -> some Sequence<UInt8> { [1] }
                public static var feed: any Feed { Bytes() }
            }
            """

        static var boxedPlan: Source.Swift.Plan {
            Source.Swift.plan(Source.Swift.declarations(in: boxed), types: Source.Swift.types(in: boxed))
        }

        @Test
        func `a some parameter is a generic parameter with its requirement`() {
            let plan = Self.boxedPlan
            let calls = Dictionary(uniqueKeysWithValues: plan.calls.map { ($0.declaration, $0) })
            let values = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0) })
            #expect(calls["Kit.take(_:)"]?.uses.first.flatMap { values[$0]?.type } == "Array<UInt8>")
            #expect(calls["Kit.read(_:)"]?.uses.first.flatMap { values[$0]?.type } == "Kit.Bytes")
            #expect(calls["Kit.peek(_:)"]?.uses.first.flatMap { values[$0]?.type } == "Kit.Bytes?")
            #expect(plan.growth.contains { $0.declaration == "Kit.take(_:)" })
        }

        @Test
        func `an any parameter gets a conforming value, boxed outside the count`() {
            let plan = Self.boxedPlan
            let call = plan.calls.first { $0.declaration == "Kit.keep(_:or:)" }
            let values = Dictionary(uniqueKeysWithValues: plan.values.map { ($0.name, $0) })
            let used = call?.uses.compactMap { values[$0] } ?? []
            #expect(used.map(\.type) == ["any Kit.Feed", "(any Error)?"])
            #expect(used.first?.uses.first.flatMap { values[$0]?.type } == "Kit.Bytes")
        }

        @Test
        func `an opaque result is consumed as it is, and expects no allocation`() {
            let call = Self.boxedPlan.calls.first { $0.declaration == "Kit.made()" }
            #expect(call?.expression == "Kit.made()")
            #expect(call?.expected == 0)
        }

        @Test
        func `an existential result is consumed as it is, and expects no allocation`() {
            let call = Self.boxedPlan.calls.first { $0.declaration == "Kit.feed" }
            #expect(call?.expression == "Kit.feed")
            #expect(call?.expected == 0)
        }

        @Test
        func `a value that takes its own existential is not built from itself`() {
            let source = """
                public protocol Feed: Sendable {}
                public struct Loop: Feed {
                    public init(_ feed: any Feed) {}
                    public var count: Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.isEmpty)
            #expect(plan.refusals.map(\.declaration).sorted() == ["Loop.count", "Loop.init(_:)"])
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a file passes on the modules it imports publicly or re-exports, inside a condition too`() {
            let source = """
                #if canImport(Glibc)
                    @_exported public import Kit_Core
                #endif
                public import Kit_Values
                @_exported import Kit_Names
                import Kit_Inner
                internal import Kit_Hidden
                """
            #expect(Source.Swift.passed(in: source) == ["Kit_Core", "Kit_Values", "Kit_Names"])
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a partly written type name is looked up in the types that enclose the declaration first`() {
            let source = """
                public enum Kit {
                    public enum Color {
                        public struct Space { public init() {} }
                    }
                    public struct Image {
                        public init(space: Color.Space) {}
                    }
                }
                public enum Other {
                    public enum Color {
                        public struct Space { public init(count: Int) {} }
                    }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Kit.Image.init") })
            #expect(plan.values.contains { $0.type == "Kit.Color.Space" })
        }
    }

    extension `Source.Swift Tests` {

        @Test func `an extension of a standard protocol written with Swift stays one, whatever a dependency calls Collection`() {
            let source = """
                extension Swift::Collection where Element == Int {
                    public var first2: Int { 0 }
                }
                """
            let shapes = ["Collection": Source.Swift.Shape(parameters: ["Value"], requirements: [])]
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), shapes: shapes)
            #expect(plan.refusals.isEmpty)
        }
    }

    extension `Source.Swift Tests` {

        @Test func `an extension written through a namespace typealias belongs to the type behind it`() {
            let dependency = """
                public enum Standard {
                    public enum Message {
                        public struct Request<Content> {
                            public init(count: Int) {}
                        }
                    }
                }
                public enum Web {
                    public typealias Message = Standard.Message
                }
                """
            let source = """
                extension Web.Message.Request where Content == Int {
                    public var size: Int { 0 }
                }
                public enum Router {
                    public typealias Request = Web.Message.Request<Int>
                    public static func read(_ request: Router.Request) -> Int { 0 }
                }
                """
            var types = Source.Swift.types(in: source)
            types.merge(.known(in: dependency, module: "Standard"))
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.refusals.isEmpty, "\(plan.refusals.map(\.reason))")
            #expect(plan.imports == ["Standard"])
            #expect(plan.values.contains { $0.type == "Standard.Message.Request<Int>" })
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a typealias inside a generic type keeps the arguments of the type that encloses it`() {
            let source = """
                public struct Geometry<Scalar, Space> {
                    public struct Point<let N: Int> {
                        public init() {}
                    }
                    public struct Orthotope<let N: Int> {
                        public init(center: Point<N>, scale: Scalar) {}
                    }
                    public typealias Rectangle = Orthotope<2>
                }
                public enum Picture {
                    public enum Space {}
                    public typealias Plane = Geometry<Double, Space>
                    public static func draw(_ frame: Picture.Plane.Rectangle) -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Picture.draw") }, "\(plan.refusals.map(\.reason)) \(plan.values.map(\.expression))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `an initializer with a parameter pack is called with an empty pack`() {
            let source = """
                public protocol Drawing {}
                public struct Reader {
                    public init<each Kind: Drawing>(_ count: Int, drawings: repeat (each Kind).Type) {}
                }
                public enum Kit {
                    public static func read(_ reader: Reader) -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Kit.read") }, "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.expression == "Reader(Self.value1)" }, "\(plan.values.map(\.expression))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a member written after generic arguments is not given the enclosing type again`() {
            let source = """
                public struct Box<Scalar> {
                    public struct Case { public init() {} }
                    public struct Shelf {
                        public static func take(_ value: Box<Scalar>.Case) -> Int { 0 }
                    }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Box.Shelf.take") }, "\(plan.refusals.map(\.reason))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a typealias of a generic type that names its parameters takes the arguments the alias above it wrote`() {
            let source = """
                public enum Axis<Space> {
                    public struct Value<Scalar> {
                        public init(_ scalar: Scalar) {}
                    }
                }
                public struct Geometry<Scalar, Space> {
                    public typealias X = Axis<Space>.Value<Scalar>
                }
                public enum Kit {
                    public enum Space {}
                    public typealias Plane = Geometry<Double, Kit.Space>
                    public static func move(_ x: Kit.Plane.X) -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Kit.move") }, "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.type == "Axis<Kit.Space>.Value<Double>" }, "\(plan.values.map(\.type))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a generic typealias takes the arguments written on it`() {
            let source = """
                public enum Angle {
                    public enum Radian {}
                }
                public struct Marked<Tag, Underlying> {
                    public init(_ underlying: Underlying) {}
                }
                extension Angle.Radian {
                    public typealias Value<Scalar> = Marked<Angle.Radian, Scalar>
                }
                public enum Kit {
                    public static func turn(_ by: Angle.Radian.Value<Double>) -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.refusals.contains { $0.declaration.hasPrefix("Kit.turn") }, "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.type == "Marked<Angle.Radian, Double>" }, "\(plan.values.map(\.type))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `a memberwise initializer a macro writes makes a value and is not counted`() {
            let source = """
                @Memberwise
                public struct Finding {
                    public let rule: Int
                    public var verdict: Verdict? = nil
                    public var known: Bool { true }
                }
                public struct Verdict {
                    public init() {}
                }
                @Memberwise
                public struct Sealed {
                    let secret: Int
                }
                public enum Kit {
                    public static func judge(_ finding: Finding) -> Int { 0 }
                    public static func open(_ sealed: Sealed) -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.contains { $0.declaration.hasPrefix("Kit.judge") }, "\(plan.refusals.map(\.reason))")
            #expect(plan.refusals.contains { $0.declaration.hasPrefix("Kit.open") })
            #expect(!plan.calls.contains { $0.declaration.hasPrefix("Finding.init") })
            #expect(plan.values.contains { $0.expression == "Finding(rule: Self.value1)" }, "\(plan.values.map(\.expression))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `key value pairs and the literal type aliases of the standard library have values`() {
            let source = """
                public enum Kit {
                    public static func pair(_ pairs: KeyValuePairs<String, Int>) -> Int { 0 }
                    public static func whole(_ value: IntegerLiteralType) -> Int { 0 }
                    public static func real(_ value: FloatLiteralType) -> Int { 0 }
                    public static func scalar(_ value: UnicodeScalar) -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source))
            #expect(plan.refusals.isEmpty, "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.type == "KeyValuePairs<String, Int>" }, "\(plan.values.map(\.type))")
        }
    }

    extension `Source.Swift Tests` {

        @Test func `an accessor type only a static property of another type returns is called on that property`() {
            let source = """
                public enum Numeric {
                    public enum Math {
                        public struct Accessor<T> {
                            package init() {}
                        }
                    }
                }
                extension Numeric.Math.Accessor where T == Double {
                    public func sine(_ x: Double) -> Double { x }
                }
                extension Swift::Double {
                    public static var math: Numeric.Math.Accessor<Double> { .init() }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.values.contains { $0.expression == "Swift::Double.math" }, "\(plan.values.map(\.expression))")
            #expect(plan.calls.contains { $0.declaration == "Numeric.Math.Accessor.sine(_:)" }, "\(plan.refusals.map(\.reason))")
        }

        @Test func `an operation type only a property of another type returns is made through a value of that type`() {
            let source = """
                public struct Disk {
                    public init() {}
                }
                extension Disk {
                    public struct Copy {
                        internal init(_ disk: Disk) {}
                        public func run() -> Int { 0 }
                    }
                    public var copy: Copy { Copy(self) }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.values.contains { $0.type == "Disk.Copy" && $0.expression.hasSuffix(".copy") }, "\(plan.values.map(\.expression))")
            #expect(plan.calls.contains { $0.declaration == "Disk.Copy.run()" }, "\(plan.refusals.map(\.reason))")
        }

        @Test func `two types that only return each other have no value`() {
            let source = """
                public struct Left {
                    public var right: Right { fatalError() }
                }
                public struct Right {
                    public var left: Left { fatalError() }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.isEmpty, "\(plan.values.map(\.expression))")
        }

        @Test func `a noncopyable value a property lends is not kept, and a literal comes before a member of another type`() {
            let source = """
                public struct Buffer {
                    public init() {}
                    public var view: View { fatalError() }
                    public var name: Name { fatalError() }
                }
                public struct View: ~Copyable {
                    public func length() -> Int { 0 }
                }
                public struct Name: ExpressibleByStringLiteral {
                    public init(stringLiteral value: String) {}
                    public func length() -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(!plan.calls.contains { $0.declaration == "View.length()" }, "\(plan.values.map(\.expression))")
            #expect(!plan.values.contains { $0.expression.hasSuffix(".name") }, "\(plan.values.map(\.expression))")
        }

        @Test func `a generic operation type is taken from the property whose type has the arguments asked for`() {
            let source = """
                public enum Decimal {}
                extension Decimal {
                    public struct Operation<Value> {
                        internal init(_ base: Value) {}
                    }
                    public struct Narrow {
                        public init() {}
                    }
                    public struct Wide {
                        public init() {}
                    }
                }
                extension Decimal.Operation where Value == Decimal.Narrow {
                    public func add() -> Int { 0 }
                }
                extension Decimal.Operation where Value == Decimal.Wide {
                    public func subtract() -> Int { 0 }
                }
                extension Decimal.Narrow {
                    public var operation: Decimal.Operation<Self> { Decimal.Operation(self) }
                }
                extension Decimal.Wide {
                    public var operation: Decimal.Operation<Self> { Decimal.Operation(self) }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.count { $0.declaration.hasPrefix("Decimal.Operation.") } == 2, "\(plan.refusals.map(\.reason)) \(plan.values.map(\.expression))")
        }

        @Test func `an operation type nested in a generic type is made through a value of the generic type`() {
            let source = """
                public struct Complex<Scalar> {
                    public init(_ real: Scalar) {}
                }
                extension Complex {
                    public struct Math {
                        internal init() {}
                    }
                    public var math: Math { Math() }
                }
                extension Complex.Math {
                    public struct Root {
                        internal init() {}
                        public func square() -> Int { 0 }
                    }
                    public var root: Root { Root() }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.contains { $0.declaration == "Complex.Math.Root.square()" }, "\(plan.refusals.map(\.reason)) \(plan.values.map(\.expression))")
            #expect(plan.values.contains { $0.type == "Complex<Swift.Int>.Math.Root" || $0.type == "Complex<Int>.Math.Root" }, "\(plan.values.map(\.type))")
        }

        @Test func `a generic wrapper whose argument is a standard type with a conformance of the package is made`() {
            let source = """
                public protocol View {}
                extension String: View {}
                public struct Styled<Base: View> {
                    public init(base: Base) {}
                    public func color() -> Int { 0 }
                }
                """
            let types = Source.Swift.types(in: source)
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: types)
            #expect(plan.calls.contains { $0.declaration == "Styled.color()" }, "\(plan.refusals.map(\.reason))")
        }

        @Test func `a value is made by a declaration with no condition before one under a condition`() {
            let source = """
                public struct Client {
                    public init(limit: Int) {}
                    #if arch(wasm32)
                    public static var fetch: Client { fatalError() }
                    #endif
                    public func send() -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.values.contains { $0.expression.hasPrefix("Client(limit: Self.") }, "\(plan.values.map(\.expression))")
        }

        @Test func `a type argument meets the requirements on its associated types that its conformance states`() {
            let source = """
                public protocol Writing {
                    associatedtype Buffer
                }
                public struct Byte {
                    public init() {}
                }
                public struct Literal<Buffer: RangeReplaceableCollection> where Buffer.Element == Byte {
                    public init(_ text: StaticString) {}
                }
                extension Literal: Writing {}
                public struct Deferred<Value> {
                    public init(_ make: () -> Value) {}
                }
                extension Deferred where Value: Writing {
                    public func writer() -> Int { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let types = plan.values.map(\.type)
            #expect(plan.calls.contains { $0.declaration == "Deferred.writer()" }, "\(plan.refusals.map(\.reason))")
            #expect(types.contains("Deferred<Literal<Array<Byte>>>"), "\(types)")
            #expect(!types.contains { $0.contains("Literal<String>") }, "\(types)")
        }

        @Test func `an element that a requirement names through Self is a type of the owner`() {
            let source = """
                public enum Alphabet {
                    public struct Code {
                        public init(_ value: UInt8) {}
                    }
                }
                extension Alphabet {
                    public static func convert<C: Swift.Collection>(_ codes: C) -> Int where C.Element == Self.Code { 0 }
                }
                public struct Shelf<Item> {
                    public struct Slot {
                        public init() {}
                    }
                }
                extension Shelf {
                    public static func fill<C: Swift.Collection>(_ slots: C) -> Int where C.Element == Self.Slot { 0 }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let declared = plan.calls.map(\.declaration)
            #expect(declared.contains("Alphabet.convert(_:)"), "\(plan.refusals.map(\.reason))")
            #expect(declared.contains("Shelf.fill(_:)"), "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.type == "Array<Alphabet.Code>" }, "\(plan.values.map(\.type))")
            #expect(plan.values.contains { $0.type == "Array<Shelf<Int>.Slot>" }, "\(plan.values.map(\.type))")
        }

        @Test func `a suite imports the module of a public import of one type`() {
            let source = """
                public import struct Kit_Byte.Byte
                internal import struct Kit_Hidden.Hidden
                import enum Kit_Plain.Plain
                #if Kit_Dates
                    public import enum Dates.Day
                #endif
                """
            #expect(Source.Swift.imports(in: source) == ["Kit_Byte"])
            #expect(Source.Swift.guarded(in: source) == ["Dates"])
        }

        @Test func `a type chosen for a parameter is not looked up in the scope of the declaration again`() {
            let source = """
                public protocol Writing {
                    associatedtype Output
                }
                public enum Writer {}
                extension Writer {
                    public struct Witness<Output>: Writing {
                        public init(_ write: () -> Output) {}
                    }
                }
                public struct Pair<Left, Right> {
                    public init(_ left: Left, _ right: Right) {}
                }
                extension Pair {
                    public struct Writer<Base: Writing> {
                        public init(_ base: Base) {}
                        public init(pair: Pair<Base, Right>) {}
                    }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            let declared = plan.calls.map(\.declaration)
            #expect(declared.contains("Pair.Writer.init(_:)"), "\(plan.refusals.map(\.reason))")
            #expect(declared.contains("Pair.Writer.init(pair:)"), "\(plan.refusals.map(\.reason))")
            #expect(!plan.values.contains { $0.type.contains(">.Writer.Witness") }, "\(plan.values.map(\.type))")
        }

        @Test func `an associated type that a conformance does not write is named through the conforming type`() {
            let source = """
                public protocol Writing {
                    associatedtype Failure: Error = Never
                }
                public enum Writer {}
                extension Writer {
                    public struct Plain: Writing {
                        public init() {}
                    }
                }
                public struct Deferred<Value> {
                    public init(_ make: () -> Value) {}
                }
                extension Deferred where Value: Writing {
                    public struct Writer<Failure: Error> {
                        public init(_ base: Deferred<Value>) where Failure == Value.Failure {}
                    }
                }
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(
                plan.calls.first { $0.declaration == "Deferred.Writer.init(_:)" }?.expression
                    == "Deferred<Writer.Plain>.Writer<Writer.Plain.Failure>(Self.value3)",
                "\(plan.calls.map(\.expression)) \(plan.refusals.map(\.reason))"
            )
        }

        @Test func `two types whose throwing initializers each take the other have no value, and the plan ends`() {
            let source = """
                public struct Tree {
                    public init(leaf: Leaf) throws(Failure) {}
                    public func count() -> Int { 0 }
                }
                public struct Leaf {
                    public init(tree: Tree) throws(Failure) {}
                }
                public struct Failure: Error {}
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(!plan.calls.contains { $0.declaration == "Tree.count()" }, "\(plan.values.map(\.expression))")
            #expect(plan.refusals.first { $0.declaration == "Tree.count()" }?.reason == "no value of Tree to call it on")
        }

        @Test func `two types whose throwing initializers each take a list of the other are made with an empty one`() {
            let source = """
                public struct Tree {
                    public init(leaves: [Leaf]) throws(Failure) {}
                    public func count() -> Int { 0 }
                }
                public struct Leaf {
                    public init(trees: [Tree]) throws(Failure) {}
                }
                public struct Failure: Error {}
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.contains { $0.declaration == "Tree.count()" }, "\(plan.refusals.map(\.reason))")
            #expect(plan.values.contains { $0.expression == "[]" })
        }

        @Test func `a type that a cycle leads back to is made by another of its initializers`() {
            let source = """
                public struct Tree {
                    public init(leaves: [Leaf]) throws(Failure) {}
                    public init(depth: Int) throws(Failure) {}
                    public func count() -> Int { 0 }
                }
                public struct Leaf {
                    public init(trees: [Tree]) throws(Failure) {}
                }
                public struct Failure: Error {}
                """
            let plan = Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source))
            #expect(plan.calls.contains { $0.declaration == "Tree.count()" }, "\(plan.refusals.map(\.reason))")
        }
    }
#endif
