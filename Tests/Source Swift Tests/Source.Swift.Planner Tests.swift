#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Planner Tests` {
        static func plan(_ source: Swift.String) -> Source.Swift.Plan {
            Source.Swift.plan(Source.Swift.declarations(in: source), types: Source.Swift.types(in: source), vocabulary: .sample)
        }

        static func told(_ source: Swift.String) -> [Swift.String] {
            let plan = plan(source)
            func inlined(_ call: Swift.String) -> Swift.String {
                plan.values.reversed().reduce(call) { $0.replacing("Self.\($1.name)", with: "‹\($1.expression)›") }
            }
            return plan.calls.map { "\($0.test) => \(inlined(($0.setup + [$0.expression]).joined(separator: "; ")))" }
                + plan.refusals.map { "✗ \($0.declaration): \($0.reason)" + ($0.detail.map { " \($0)" } ?? "") }
                + plan.growth.map { "↑ \($0.test)" } + plan.unsized.map { "↑✗ \($0.declaration): \($0.reason)" }
        }

        @Test
        func `a type with a known text is made from it, and a type outside the table as before`() {
            let source = """
                public enum Email {
                    public struct Address {
                        public init(_ bytes: [UInt8]) throws {}
                        public init<S: StringProtocol>(_ string: S) throws {}
                    }
                }
                public enum IETF { public enum RFC { public enum `1123` {
                    public struct Domain {
                        public init(labels: [String]) throws {}
                        public init(_ string: some StringProtocol) throws {}
                    }
                } } }
                public struct Domain {
                    public init(rfc1123: IETF.RFC.`1123`.Domain) {}
                }
                public struct Name {
                    public init(_ bytes: [UInt8]) throws {}
                    public init(_ string: String) throws {}
                }
                public enum Kit {
                    public static func send(_ address: Email.Address) {}
                    public static func find(_ domain: Domain) {}
                    public static func call(_ name: Name) {}
                }
                """
            #expect(
                Self.told(source).filter { $0.hasPrefix("Kit.") } == [
                    #"Kit.send(_:) makes no allocation => Kit.send(‹try! Email.Address("a@example.com")›)"#,
                    #"Kit.find(_:) makes no allocation => Kit.find(‹Domain(rfc1123: ‹try! IETF.RFC.`1123`.Domain("example.com")›)›)"#,
                    #"Kit.call(_:) makes no allocation => Kit.call(‹try! Name(‹[1, 2, 3]›)›)"#,
                ]
            )
        }

        @Test(arguments: ["IETF.RFC.`6531`.Mailbox", "IETF::IETF.RFC.`6531`.Mailbox"])
        func `a call that takes an e-mail address, or a list of them, is given one that parses`(type: Swift.String) {
            let plan = Self.plan(
                """
                public enum IETF { public enum RFC { public enum `6531` {
                    public struct Mailbox {
                        public init(_ text: some StringProtocol) throws {}
                        public init(utf8 bytes: [UInt8]) throws {}
                    }
                } } }
                public enum Path {
                    public static func create(from: \(type), to: [\(type)]) {}
                }
                """
            )
            #expect(plan.calls.contains { $0.declaration == "Path.create(from:to:)" })
            let addresses = plan.values.map(\.expression).filter { $0.contains("Mailbox(") }
            #expect(!addresses.isEmpty)
            #expect(addresses.allSatisfy { $0 == "try! \(type)(\"a@example.com\")" })
        }

        @Test
        func `a reference name, an object id and a signature header are made from a valid text`() {
            let source = """
                public enum Git {
                    public enum Ref { public struct Name { public init(_ text: String) throws {} } }
                    public enum Object { public struct ID { public init(_ text: String) throws {} } }
                }
                public enum IETF { public enum RFC { public enum `7515` {
                    public struct Header {
                        public init(json: [String: String]) throws {}
                        public init(algorithm: String, type: String? = nil) throws {}
                    }
                } } }
                public enum Kit {
                    public static func move(_ name: Git.Ref.Name) {}
                    public static func read(_ id: Git.Object.ID) {}
                    public static func sign(_ header: IETF.RFC.`7515`.Header) {}
                }
                """
            #expect(
                Self.told(source).filter { $0.hasPrefix("Kit.") } == [
                    #"Kit.move(_:) makes no allocation => Kit.move(‹try! Git.Ref.Name("refs/heads/main")›)"#,
                    #"Kit.read(_:) makes no allocation => Kit.read(‹try! Git.Object.ID("0123456789abcdef0123456789abcdef01234567")›)"#,
                    #"Kit.sign(_:) makes no allocation => Kit.sign(‹try! IETF.RFC.`7515`.Header(algorithm: "RS256")›)"#,
                ]
            )
        }

        @Test
        func `an interface is answered with an empty object before the factory the package has for it`() {
            let source = """
                public enum HTTP { public protocol Interface {} }
                public struct API: Sendable {
                    public static func answering(_ value: Int) -> API { fatalError() }
                }
                extension API: HTTP.Interface {}
                public enum Kit { public static func send(_ api: API) {} }
                """
            let told = Self.told(source).filter { $0.hasPrefix("Kit.send") }
            #expect(told.count == 1)
            #expect(told.allSatisfy { $0.contains("API(sending:") && !$0.contains("API.answering(") }, "\(told)")
        }

        @Test
        func `a member two protocols share is called on a type of each, and one with no type left is listed`() {
            let source = """
                public protocol A {}; public protocol B {}; public protocol C {}
                extension A { public var size: Int { 0 } }
                extension B { public var size: Int { 0 } }
                extension C { public var size: Int { 0 } }
                public struct X: A, B { public init() {} }
                public struct Y: B, C { public init() {} }
                """
            #expect(
                Self.told(source) == [
                    #"A.size makes no allocation => ‹X()›.size"#,
                    #"B.size makes no allocation => ‹Y()›.size"#,
                    #"X.init() makes no allocation => X()"#,
                    #"Y.init() makes no allocation => Y()"#,
                    #"✗ C.size: its call is the same as another declaration's, and no standard type tells them apart B.size"#,
                ]
            )
        }

        @Test
        func `a member of a second protocol whose only type has the first's is listed with it`() {
            let source = """
                public protocol A {}; public protocol B {}
                extension A { public var size: Int { 0 } }
                extension B { public var size: Int { 0 } }
                public struct X: A, B { public init() {} }
                """
            #expect(
                Self.told(source) == [
                    #"A.size makes no allocation => ‹X()›.size"#,
                    #"X.init() makes no allocation => X()"#,
                    #"✗ B.size: its call is the same as another declaration's, and no standard type tells them apart A.size"#,
                ]
            )
        }

        @Test
        func `two overloads grow under names of their own, and one without distinct keys is told`() {
            let source = """
                public func count(of a: String) -> Int { 0 }
                public func count(of a: [Int]) -> Int { 0 }
                public func tail(of a: Substring) -> Int { 0 }
                public func keyed(_ a: [Bool: Int]) -> Int { 0 }
                """
            #expect(
                Self.told(source) == [
                    #"count(of:) makes no allocation => count(of: ‹"a"›)"#,
                    #"count(of:) makes no allocation 2 => count(of: ‹[1, 2, 3]›)"#,
                    #"tail(of:) makes no allocation => tail(of: ‹"a"›)"#,
                    #"keyed(_:) makes no allocation => keyed(‹[‹true›: ‹1›]›)"#,
                    #"↑ count(of:) grows with its input"#,
                    #"↑ count(of:) grows with its input 2"#,
                    #"↑ tail(of:) grows with its input"#,
                    #"↑✗ keyed(_:): its [Bool: Int] parameter has no way to make 1024 distinct keys"#,
                ]
            )
        }

        @Test
        func `a closure ignores what it is handed, and one that must make an unknown value has none`() {
            let source = """
                public func run(_ body: () -> Unknown) {}
                public func pair(_ body: (Int, Int) -> Int, _ other: (Int) -> Void) {}
                """
            #expect(
                Self.told(source) == [
                    #"pair(_:_:) makes no allocation => pair({ _, _ in ‹1› }, { _ in })"#,
                    #"✗ run(_:): no value for a parameter of type a closure's result"#,
                ]
            )
        }

        @Test
        func `operators and a static subscript are written as they are called, one with a defaulted operand is listed`() {
            let source = """
                extension Kit {
                public static subscript(_ i: Int) -> Int { 0 }
                public static func + (a: Kit, b: Int = 0) -> Int { 0 }
                public static prefix func - (a: Kit = .init()) -> Int { 0 }
                public static postfix func ++ (a: Kit = .init()) -> Int { 0 }
                public static func * (a: Int, b: Int) -> Int { 0 }
                public static prefix func ! (a: Int) -> Int { 0 }
                public static postfix func % (a: Int) -> Int { 0 }
                }
                """
            #expect(
                Self.told(source) == [
                    #"Kit.subscript(_:) makes no allocation => Kit[‹1›]"#,
                    #"Kit.*(_:_:) makes no allocation => (‹1› * ‹1›)"#,
                    #"Kit.prefix !(_:) makes no allocation => (!‹1›)"#,
                    #"Kit.postfix %(_:) makes no allocation => (‹1›%)"#,
                    #"✗ Kit.+(_:_:): no value for a parameter of type Kit"#,
                    #"✗ Kit.prefix -(_:): an operator with defaulted operands"#,
                    #"✗ Kit.postfix ++(_:): an operator with defaulted operands"#,
                ]
            )
        }

        @Test
        func `a value is made by no initializer that takes the type itself or changes its argument`() {
            let source = """
                public struct Kit { public init(copy: Kit) {}; public init(rest: inout String) {}; public init(size: Int) {} }
                public func use(_ kit: Kit) {}
                """
            #expect(
                Self.told(source) == [
                    #"Kit.init(copy:) makes no allocation => Kit(copy: ‹Kit(size: ‹1›)›)"#,
                    #"Kit.init(rest:) makes no allocation => var argument1 = ‹"a"›; Kit(rest: &argument1)"#,
                    #"Kit.init(size:) makes no allocation => Kit(size: ‹1›)"#,
                    #"use(_:) makes no allocation => use(‹Kit(size: ‹1›)›)"#,
                    #"↑ Kit.init(rest:) grows with its input"#,
                ]
            )
        }

        @Test
        func `an overload whose rival has an unlabeled default passes its own labeled one`() {
            let source = """
                public func f(a: Int = 0, x: Int) {}
                public func f(_ b: Int = 0, x: Int) {}
                """
            #expect(
                Self.told(source) == [
                    #"f(a:x:) makes no allocation => f(a: ‹1›, x: ‹1›)"#,
                    #"f(_:x:) makes no allocation => f(x: ‹1›)"#,
                ]
            )
        }

        @Test
        func `a generic parameter meets the requirement of the type it is written into, not that of another parameter`() {
            let source = """
                public protocol P {}; public protocol Q {}
                public struct A: P { public init() {} }
                public struct B: Q { public init() {} }
                public struct Box<T: P, U: Q> { public init() {} }
                public func f<T>(_ box: Box<T, B>) {}
                """
            #expect(
                Self.told(source) == [
                    #"A.init() makes no allocation => A()"#,
                    #"B.init() makes no allocation => B()"#,
                    #"Box.init() makes no allocation => Box<A, B>()"#,
                    #"f(_:) makes no allocation => f(‹Box<A, B>()›)"#,
                ]
            )
        }

        @Test
        func `an extension of a protocol states its requirements with or without Self`() {
            let source = """
                public protocol P { associatedtype Item }; public protocol Q {}
                public struct A: P, Q { public init() {}; public typealias Item = Int }
                extension P where Self: Q { public func a() -> Int { 0 } }
                extension P where Self.Item == Int { public func b(_ item: Item) -> Item { item } }
                extension P { public func c<T: Q>(_ t: T) -> Int { 0 } }
                extension P where Item: Hashable { public func d(_ item: Self.Item) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"A.init() makes no allocation => A()"#,
                    #"P.a() makes no allocation => ‹A()›.a()"#,
                    #"P.b(_:) makes no allocation => ‹A()›.b(‹1›)"#,
                    #"P.c(_:) makes no allocation => (‹A()›.c(‹A()›) as Swift.Int)"#,
                    #"P.d(_:) makes no allocation => ‹A()›.d(‹1›)"#,
                ]
            )
        }

        @Test
        func `a requirement on Self of a type is one on its parameter`() {
            let source = """
                public struct Box<Item> { public init(_ item: Item) {} }
                extension Box where Self.Item == Int { public func a() -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"Box.a() makes no allocation => ‹Box<Int>(‹1›)›.a()"#,
                ]
            )
        }

        @Test
        func `an element that is a later generic parameter waits for it`() {
            let source = """
                public func f<S: Sequence, T: Hashable>(_ s: S, _ t: T) where S.Element == T {}
                """
            #expect(
                Self.told(source) == [
                    #"f(_:_:) makes no allocation => f(‹[‹1›]›, ‹1›)"#,
                    #"↑ f(_:_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `requirements on associated types that no type meets are told, and others give the first type that does`() {
            let source = """
                public func f<T>(_ t: T) where T.Foo == Int {}
                public func g<S: Sequence>(_ s: S) where S.Element == Int, S.Index == Int {}
                public func h<S: Sequence>(_ s: S) where S.Iterator: Unmet {}
                public func i<S: Collection>(_ s: S) where S.Index: Comparable, S.Element: Hashable {}
                """
            #expect(
                Self.told(source) == [
                    #"g(_:) makes no allocation => g(‹[‹1›]›)"#,
                    #"i(_:) makes no allocation => i(‹[‹1›]›)"#,
                    #"✗ f(_:): no known type meets the requirements on T's associated types"#,
                    #"✗ h(_:): no known type conforms to Sequence"#,
                    #"↑ g(_:) grows with its input"#,
                    #"↑ i(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `generic parameters that are each other are told as a loop`() {
            let source = """
                public func f<A, B>(_ a: A, _ b: B) where A == B, B == A {}
                """
            #expect(
                Self.told(source) == [
                    #"✗ f(_:_:): generic parameters that are the same as each other in a loop"#
                ]
            )
        }

        @Test
        func `a protocol that only an array of itself conforms to has no type`() {
            let source = """
                public protocol P {}
                extension Array: P where Element: P {}
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"✗ f(_:): no known type conforms to P"#
                ]
            )
        }

        @Test
        func `an array conforms with the element its condition asks for, and with no other`() {
            let source = """
                public protocol P {}; public protocol Q {}
                extension Int: Q {}
                extension Array: P where Element: Q {}
                public func f<T: P>(_ t: T) {}
                public func g<T: P>(_ t: T) where T.Element == Int {}
                public func h<T: P>(_ t: T) where T.Element == String {}
                public func i<S: Sequence>(_ s: S) where S.Element: P {}
                """
            #expect(
                Self.told(source) == [
                    #"f(_:) makes no allocation => f(‹[‹1›]›)"#,
                    #"g(_:) makes no allocation => g(‹[‹1›]›)"#,
                    #"✗ h(_:): no known type conforms to P"#,
                    #"✗ i(_:): no known type conforms to Sequence"#,
                    #"↑ f(_:) grows with its input"#,
                    #"↑ g(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `an async sequence has the element its requirement asks for`() {
            let source = """
                public protocol P {}; public protocol R {}
                public struct X: P { public init() {} }
                public func a<S: AsyncSequence>(_ s: S) where S.Element: P {}
                public func b<S: AsyncSequence>(_ s: S) where S.Element: R {}
                public func c<S: AsyncSequence>(_ s: S) where S.Element: Hashable, S.Failure == Never {}
                public func d(_ s: AsyncStream<Int>) {}
                """
            #expect(
                Self.told(source) == [
                    #"X.init() makes no allocation => X()"#,
                    #"a(_:) makes no allocation => a(‹Counted_Sequence<X, Swift.Never>()›)"#,
                    #"c(_:) makes no allocation => c(‹Counted_Sequence<Swift.Int, Swift.Never>()›)"#,
                    #"d(_:) makes no allocation => d(‹AsyncStream<Swift.Int> { $0.finish() }›)"#,
                    #"✗ b(_:): no known type conforms to AsyncSequence"#,
                ]
            )
        }

        @Test
        func `an async sequence whose element is a collection has the collection of the element it names`() {
            let source = """
                public func a<S: AsyncSequence>(_ s: S) where S.Element: Collection<UInt8> {}
                public func b<S: AsyncSequence>(_ s: S) where S.Element: Swift::Collection<Int> {}
                """
            #expect(
                Self.told(source) == [
                    #"a(_:) makes no allocation => a(‹Counted_Sequence<Swift.Array<Swift.UInt8>, Swift.Never>()›)"#,
                    #"b(_:) makes no allocation => b(‹Counted_Sequence<Swift.Array<Swift.Int>, Swift.Never>()›)"#,
                ]
            )
        }

        @Test
        func `a method of a type over an async sequence of collections has a value to be called on`() {
            let source = """
                public struct Parts<Base: AsyncSequence> where Base.Element: Collection<UInt8> {
                    public init(_ base: Base) {}
                    public func first() -> Int { 0 }
                }
                """
            let told = Self.told(source)
            #expect(told.contains { $0.hasPrefix("Parts.first() makes no allocation => ") }, "\(told)")
        }

        @Test
        func `an array that conforms for one element is taken with it, and its alias read`() {
            let source = """
                public protocol P { associatedtype Item }
                extension Array: P where Element == Int { public typealias Item = Element }
                extension P { public func a(_ item: Item) -> Item { item } }
                """
            #expect(
                Self.told(source) == [
                    #"P.a(_:) makes no allocation => ‹[‹1›]›.a(‹1›)"#
                ]
            )
        }

        @Test
        func `an initializer is used where the type's argument meets its extension`() {
            let source = """
                public protocol P {}
                extension Int: P {}
                public struct Box<T> {}
                extension Box where T: P { public init(p: Int) {} }
                extension Box where T == String { public init(s: Int) {} }
                extension Box where T.Element == Int { public init(e: Int) {} }
                public func a(_ b: Box<Int>) {}
                public func b(_ b: Box<String>) {}
                public func c(_ b: Box<[Int]>) {}
                public func d(_ b: Box<Bool>) {}
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(p:) makes no allocation => Box<Int>(p: ‹1›)"#,
                    #"Box.init(s:) makes no allocation => Box<String>(s: ‹1›)"#,
                    #"Box.init(e:) makes no allocation => Box<Array<Int>>(e: ‹1›)"#,
                    #"a(_:) makes no allocation => a(‹Box<Int>(p: ‹1›)›)"#,
                    #"b(_:) makes no allocation => b(‹Box<String>(s: ‹1›)›)"#,
                    #"✗ c(_:): no value for a parameter of type Box<[Int]>"#,
                    #"✗ d(_:): no value for a parameter of type Box<Bool>"#,
                ]
            )
        }

        @Test
        func `an array that conforms to two protocols under one condition meets both`() {
            let source = """
                public protocol P {}; public protocol Q {}; public protocol H {}
                extension Int: H {}
                extension Array: P where Element: H { public typealias One = Int }
                extension Array: Q where Element: H { public typealias Two = Int }
                public func f<T: P & Q>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"f(_:) makes no allocation => f(‹[‹1›]›)"#,
                    #"↑ f(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `a conformance without a condition stands beside one with it`() {
            let source = """
                public protocol P {}; public protocol H {}
                extension Array: P where Element: H {}
                extension Array: P {}
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"f(_:) makes no allocation => f(‹[‹1›]›)"#,
                    #"↑ f(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `a type generic over an async sequence is given one of the element it asks for`() {
            let source = """
                public protocol P {}
                public struct Feed<S: AsyncSequence>: P where S.Element == String { public init() {} }
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"Feed.init() makes no allocation => Feed<Counted_Sequence<String, Never>>()"#,
                    #"f(_:) makes no allocation => f(‹Feed<Counted_Sequence<String, Never>>()›)"#,
                ]
            )
        }

        @Test
        func `a type generic over a collection is given a string`() {
            let source = """
                public protocol P {}
                public struct Feed<S: Collection>: P { public init() {} }
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"Feed.init() makes no allocation => Feed<Array<Int>>()"#,
                    #"f(_:) makes no allocation => f(‹Feed<String>()›)"#,
                ]
            )
        }

        @Test
        func `a type generic over a collection of one element is given an array of it`() {
            let source = """
                public protocol P {}
                public struct Feed<S: Collection>: P where S.Element == Int { public init() {} }
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"Feed.init() makes no allocation => Feed<Array<Int>>()"#,
                    #"f(_:) makes no allocation => f(‹Feed<Array<Int>>()›)"#,
                ]
            )
        }

        @Test
        func `a type generic over what only it is has no value`() {
            let source = """
                public protocol P {}
                public struct Feed<S: P>: P { public init() {} }
                public func f<T: P>(_ t: T) {}
                """
            #expect(
                Self.told(source) == [
                    #"✗ Feed.init(): no known type conforms to P"#,
                    #"✗ f(_:): no known type conforms to P"#,
                ]
            )
        }

        @Test
        func `a conforming type's aliases give the protocol's associated types, one at the top level none`() {
            let source = """
                public typealias Whole = Int
                public protocol P { associatedtype Item; associatedtype Other }
                public struct Box<T>: P where T == Int { public init(_ t: T) {}; public typealias Item = T; public typealias Other = Whole }
                extension P { public func a(_ item: Item, _ other: Other) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"P.a(_:_:) makes no allocation => ‹Box<Int>(‹1›)›.a(‹1›, ‹‹1››)"#,
                ]
            )
        }

        @Test
        func `an infix operator with a defaulted operand is listed`() {
            let source = """
                extension Kit { public static func + (a: Int, b: Int = 0) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"✗ Kit.+(_:_:): an operator with defaulted operands"#
                ]
            )
        }

        @Test
        func `a nested type named through its owner takes the owner's arguments, and Self's element is the conformer's`() {
            let source = """
                public struct Box<T> { public init(_ t: T) {}; public struct Index { public init() {} } }
                extension Box { public func at(_ i: Box.Index, _ j: Index) -> Int { 0 }; public func made() -> Index { .init() } }
                public protocol P { associatedtype Element }
                public struct A: P { public init() {}; public typealias Element = Int }
                extension P { public func a(_ e: P.Element, _ f: Self.Element) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"Box.Index.init() makes no allocation => Box<Int>.Index()"#,
                    #"Box.made() makes no allocation => ‹Box<Int>(‹1›)›.made()"#,
                    #"A.init() makes no allocation => A()"#,
                    #"P.a(_:_:) makes no allocation => ‹A()›.a(‹1›, ‹1›)"#,
                    #"✗ Box.at(_:_:): no value for a parameter of type Index"#,
                ]
            )
        }

        @Test
        func `a member of a generic parameter is the chosen type's, and one it lacks is told`() {
            let source = """
                public func f<S: Collection>(_ s: S, _ e: S.Element, _ i: S.Index) {}
                public func g<S: Collection>(_ s: S, _ e: S.Element.Stride) {}
                public func h<S: Hashable>(_ s: S, _ e: S.Other) {}
                """
            #expect(
                Self.told(source) == [
                    #"f(_:_:_:) makes no allocation => f(‹[‹1›]›, ‹1›, ‹1›)"#,
                    #"✗ g(_:_:): no value for a parameter of type S.Element.Stride"#,
                    #"✗ h(_:_:): no value for a parameter of type Int.Other"#,
                    #"↑ f(_:_:_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `a value is made through tuples, collections and ranges, and none of an unknown type or past eight levels`() {
            let source = """
                public func f(_ a: [[[[[[[[[[Bool]]]]]]]]]]) {}
                public func g(_ a: Unknown?) {}
                public func h(_ a: (Int)) {}
                public func i(_ a: (Int, Unknown)) {}
                public func j(_ a: [Unknown: Int]) {}
                public func k(_ a: [Unknown]) {}
                public func l(_ a: Set<Unknown>) {}
                public func m(_ a: Dictionary<Int>) {}
                public func n(_ a: (x: Int, [Int: Bool])) {}
                public func o(_ a: KeyValuePairs<Int, Bool>, _ b: Range<Int>, _ c: ClosedRange<Int>, _ d: Result<Int, any Error>, _ e: Optional<Int>) {}
                public func p(_ a: Int.Type) {}
                """
            #expect(
                Self.told(source) == [
                    #"h(_:) makes no allocation => h(‹1›)"#,
                    #"n(_:) makes no allocation => n(‹(x: ‹1›, ‹[‹1›: ‹true›]›)›)"#,
                    #"o(_:_:_:_:_:) makes no allocation => o(‹[‹1›: ‹true›]›, ‹‹1›..<‹1››, ‹‹1›...‹1››, ‹.success(‹1›)›, ‹‹1››)"#,
                    #"p(_:) makes no allocation => p(‹Int.self›)"#,
                    #"✗ f(_:): no value for a parameter of type [[[[[[[[[[Bool]]]]]]]]]]"#,
                    #"✗ g(_:): no value for a parameter of type Unknown?"#,
                    #"✗ i(_:): no value for a parameter of type (Int, Unknown)"#,
                    #"✗ j(_:): no value for a parameter of type [Unknown: Int]"#,
                    #"✗ k(_:): no value for a parameter of type [Unknown]"#,
                    #"✗ l(_:): no value for a parameter of type Set<Unknown>"#,
                    #"✗ m(_:): no value for a parameter of type Dictionary<Int>"#,
                ]
            )
        }

        @Test
        func `an alias gives the type it names with its arguments, and one that leads to itself or nowhere has none`() {
            let source = """
                public typealias Gone = Unknown
                public typealias Pair<A, B> = (A, B)
                public typealias Me = Other::Me
                public func a(_ g: Gone) {}
                public func b(_ p: Pair<Int, Bool>) {}
                public func c(_ p: Pair<Int>) {}
                public func d(_ m: Me) {}
                """
            #expect(
                Self.told(source) == [
                    #"b(_:) makes no allocation => b(‹‹(‹1›, ‹true›)››)"#,
                    #"✗ a(_:): no value for a parameter of type Gone"#,
                    #"✗ c(_:): no value for a parameter of type Pair<Int>"#,
                    #"✗ d(_:): no value for a parameter of type Me"#,
                ]
            )
        }

        @Test
        func `a type nested in two generic types takes the arguments of each`() {
            let source = """
                public struct Outer<A> { public init(_ a: A) {}; public struct Inner<B> { public init(_ b: B) {}; public typealias Both = (A, B); public typealias One = A; public struct Leaf { public init() {} } } }
                public func a(_ i: Outer<Int>.Inner<Bool>) {}
                public func b(_ i: Outer<Int>.Inner<Bool>.Both) {}
                public func c(_ i: Outer<Int>.Inner<Bool>.One) {}
                public func d(_ i: Outer<Int>.Inner<Bool>.Leaf) {}
                extension Outer.Inner { public func e(_ l: Leaf, _ i: Inner<B>) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Outer.init(_:) makes no allocation => Outer<Int>(‹1›)"#,
                    #"Outer.Inner.init(_:) makes no allocation => Outer<Int>.Inner<Int>(‹1›)"#,
                    #"Outer.Inner.Leaf.init() makes no allocation => Outer<Int>.Inner<Int>.Leaf()"#,
                    #"a(_:) makes no allocation => a(‹Outer<Int>.Inner<Bool>(‹true›)›)"#,
                    #"b(_:) makes no allocation => b(‹‹(‹1›, ‹true›)››)"#,
                    #"c(_:) makes no allocation => c(‹‹1››)"#,
                    #"d(_:) makes no allocation => d(‹Outer<Int>.Inner<Bool>.Leaf()›)"#,
                    #"✗ Outer.Inner.e(_:_:): no value for a parameter of type Leaf"#,
                ]
            )
        }

        @Test
        func `a generic type in a namespace reads the namespace's types`() {
            let source = """
                public enum Kit { public struct Item { public init() {} } }
                extension Kit { public struct Box<T> { public init(_ t: T) {} } }
                extension Kit.Box { public func a(_ i: Item) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Kit.Item.init() makes no allocation => Kit.Item()"#,
                    #"Kit.Box.init(_:) makes no allocation => Kit.Box<Int>(‹1›)"#,
                    #"Kit.Box.a(_:) makes no allocation => ‹Kit.Box<Int>(‹1›)›.a(‹Kit.Item()›)"#,
                ]
            )
        }

        @Test
        func `a generic type written without its arguments has no value`() {
            let source = """
                public struct Box<T> { public init(_ t: T) {} }
                public func a(_ b: Box) {}
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"✗ a(_:): no value for a parameter of type Box"#,
                ]
            )
        }

        @Test
        func `an existential is given a type that conforms with the element it states`() {
            let source = """
                public protocol Reading<Element> { associatedtype Element }
                public struct A: Reading { public init() {}; public typealias Element = Int }
                public struct B: Reading { public init() {}; public typealias Element = Bool }
                public func a(_ r: any Reading<Bool>) {}
                public func b(_ r: (any Reading<Int>)?) {}
                public func c(_ r: any Reading<String>) {}
                public func d(_ r: any Hashable) {}
                public func e(_ r: any Hashable & Sendable) {}
                public func f(_ r: any Reading.Type) {}
                public func g<T: Plain<Int>>(_ t: T) {}
                public protocol Plain {}
                public func h(_ r: [Reading]) {}
                """
            #expect(
                Self.told(source) == [
                    #"A.init() makes no allocation => A()"#,
                    #"B.init() makes no allocation => B()"#,
                    #"a(_:) makes no allocation => a(‹‹B()››)"#,
                    #"b(_:) makes no allocation => b(‹‹‹A()›››)"#,
                    #"d(_:) makes no allocation => d(‹‹1››)"#,
                    #"e(_:) makes no allocation => e(‹‹1››)"#,
                    #"h(_:) makes no allocation => h(‹[‹‹A()››]›)"#,
                    #"✗ c(_:): no value for a parameter of type any Reading<String>"#,
                    #"✗ f(_:): no value for a parameter of type any Reading.Type"#,
                    #"✗ g(_:): no known type conforms to Plain<Int>"#,
                    #"↑ h(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `a throwing initializer makes a value when no other does`() {
            let source = """
                public struct Key { public init(_ bytes: [UInt8]) throws {} }
                public struct Two { public init(a: Int) throws {}; public init(b: Bool) throws {} }
                public func a(_ k: Key) {}
                public func b(_ k: Two) {}
                """
            #expect(
                Self.told(source) == [
                    #"Key.init(_:) makes no allocation => try? Key(‹[1, 2, 3]›)"#,
                    #"Two.init(a:) makes no allocation => try? Two(a: ‹1›)"#,
                    #"Two.init(b:) makes no allocation => try? Two(b: ‹true›)"#,
                    #"a(_:) makes no allocation => a(‹try! Key(‹[1, 2, 3]›)›)"#,
                    #"b(_:) makes no allocation => b(‹try! Two(a: ‹1›)›)"#,
                    #"↑ Key.init(_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `an actor's member and a span are listed with why`() {
            let source = """
                public actor Clerk { public init() {} }
                extension Clerk { public func a() -> Int { 0 } }
                public struct Own { public init() {}; public var span: Span<Int> { s }; public func raw() -> RawSpan { s } }
                """
            #expect(
                Self.told(source) == [
                    #"Clerk.init() makes at most one allocation => Clerk()"#,
                    #"Own.init() makes no allocation => Own()"#,
                    #"✗ Clerk.a(): a member isolated to an actor, called with await"#,
                    #"✗ Own.span: returns a nonescapable value, which a count cannot keep"#,
                    #"✗ Own.raw(): returns a nonescapable value, which a count cannot keep"#,
                ]
            )
        }

        @Test
        func `the result of a generic call is written with its type, and a some parameter given one`() {
            let source = """
                public func a<T>(_ t: T) -> some Hashable { t }
                public func b<T>(_ t: T) throws -> T { t }
                public func c<T>(_ t: T) -> Void {}
                public func d(_ t: some Hashable, _ u: (some Collection)?) -> Int { 0 }
                """
            #expect(
                Self.told(source) == [
                    #"a(_:) makes no allocation => a(‹1›)"#,
                    #"b(_:) makes no allocation => ((try? b(‹1›)) as Swift.Int?)"#,
                    #"c(_:) makes no allocation => c(‹1›)"#,
                    #"d(_:_:) makes no allocation => d(‹1›, ‹‹[‹1›]››)"#,
                ]
            )
        }

        @Test
        func `the first throwing initializer that can be called makes the value`() {
            let source = """
                public struct Seed { public init(_ bytes: [UInt8]) throws {}; public init(_ bytes: [UInt8], name: String) throws {} }
                public func a(_ s: Seed) {}
                """
            #expect(
                Self.told(source) == [
                    #"Seed.init(_:) makes no allocation => try? Seed(‹[1, 2, 3]›)"#,
                    #"Seed.init(_:name:) makes no allocation => try? Seed(‹[1, 2, 3]›, name: ‹"a"›)"#,
                    #"a(_:) makes no allocation => a(‹try! Seed(‹[1, 2, 3]›)›)"#,
                    #"↑ Seed.init(_:) grows with its input"#,
                    #"↑ Seed.init(_:name:) grows with its input"#,
                    #"↑ Seed.init(_:name:) grows with its input 1 alone"#,
                    #"↑ Seed.init(_:name:) grows with its input 2 alone"#,
                ]
            )
        }

        @Test
        func `a type named in a generic type's extension has the type's arguments`() {
            let source = """
                public protocol P { associatedtype Item }
                public struct Box<T> { public init(_ t: T) {}; public struct Leaf { public init() {} } }
                extension Box { public func a<S: P>(_ s: S) -> Int where S.Item == Leaf { 0 } }
                public struct X: P { public init() {}; public typealias Item = Box<Int>.Leaf }
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"Box.Leaf.init() makes no allocation => Box<Int>.Leaf()"#,
                    #"Box.a(_:) makes no allocation => (‹Box<Int>(‹1›)›.a(‹X()›) as Swift.Int)"#,
                    #"X.init() makes no allocation => X()"#,
                ]
            )
        }

        @Test
        func `a value is lent by a property or a static function of another type that returns it`() {
            let source = """
                public struct Op { public func run() {} }
                public struct Wide<T> { public func run() {} }
                public struct Holder { public init() {}; public var op: Op { .init() }; public func wide(_ u: Unknown) -> Wide<Int> { .init() } ; public static func wide(_ i: Int) -> Wide<Bool> { .init() } }
                public func a(_ o: Op) {}
                public func b(_ o: Wide<Int>) {}
                public func c(_ o: Wide<Bool>) {}
                """
            #expect(
                Self.told(source) == [
                    #"Op.run() makes no allocation => ‹‹Holder()›.op›.run()"#,
                    #"Holder.init() makes no allocation => Holder()"#,
                    #"Holder.op makes no allocation => ‹Holder()›.op"#,
                    #"Holder.wide(_:) makes no allocation => Holder.wide(‹1›)"#,
                    #"a(_:) makes no allocation => a(‹‹Holder()›.op›)"#,
                    #"c(_:) makes no allocation => c(‹Holder.wide(‹1›)›)"#,
                    #"✗ Wide.run(): no value of Wide to call it on"#,
                    #"✗ Holder.wide(_: Unknown): no value for a parameter of type Unknown"#,
                    #"✗ b(_:): no value for a parameter of type Wide<Int>"#,
                ]
            )
        }

        @Test
        func `a generic type lends a nested value where its own argument meets the extension`() {
            let source = """
                public protocol Q {}
                extension Int: Q {}
                public struct Box<T> { public init(_ t: T) {} }
                extension Box { public struct Op { public func run() {} }; public struct Key { public func run() {} }; public struct Lock { public func run() {} } }
                extension Box { public var op: Op { .init() } }
                extension Box where T: Q { public var key: Key { .init() } }
                extension Box where T == String { public var lock: Lock { .init() } }
                public func a(_ o: Box<Int>.Op) {}
                public func b(_ o: Box<Int>.Key) {}
                public func c(_ o: Box<Bool>.Key) {}
                public func d(_ o: Box<Bool>.Lock) {}
                public func e(_ o: Box<String>.Lock) {}
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:) makes no allocation => Box<Int>(‹1›)"#,
                    #"Box.Op.run() makes no allocation => ‹‹Box<Int>(‹1›)›.op›.run()"#,
                    #"Box.Key.run() makes no allocation => ‹‹Box<Int>(‹1›)›.key›.run()"#,
                    #"Box.op makes no allocation => ‹Box<Int>(‹1›)›.op"#,
                    #"Box.key makes no allocation => ‹Box<Int>(‹1›)›.key"#,
                    #"Box.lock makes no allocation => ‹Box<String>(‹"a"›)›.lock"#,
                    #"a(_:) makes no allocation => a(‹‹Box<Int>(‹1›)›.op›)"#,
                    #"b(_:) makes no allocation => b(‹‹Box<Int>(‹1›)›.key›)"#,
                    #"e(_:) makes no allocation => e(‹‹Box<String>(‹"a"›)›.lock›)"#,
                    #"✗ Box.Lock.run(): no value of Box.Lock to call it on"#,
                    #"✗ c(_:): no value for a parameter of type Box<Bool>.Key"#,
                    #"✗ d(_:): no value for a parameter of type Box<Bool>.Lock"#,
                ]
            )
        }

        @Test
        func `types that only lend each other have no value`() {
            let source = """
                public struct Loop { public var next: Loop { self }; public var other: Pool { .init() } }
                public struct Pool { public var loop: Loop { .init() } }
                public func a(_ l: Loop) {}
                """
            #expect(
                Self.told(source) == [
                    #"✗ Loop.next: no value of Loop to call it on"#,
                    #"✗ Loop.other: no value of Loop to call it on"#,
                    #"✗ Pool.loop: no value of Pool to call it on"#,
                    #"✗ a(_:): no value for a parameter of type Loop"#,
                ]
            )
        }

        @Test
        func `a noncopyable value is not lent`() {
            let source = """
                public struct Token: ~Copyable { public func run() {} }
                public struct Holder { public init() {}; public var token: Token { .init() } }
                public func a(_ t: borrowing Token) {}
                """
            #expect(
                Self.told(source) == [
                    #"Holder.init() makes no allocation => Holder()"#,
                    #"Holder.token makes no allocation => ‹Holder()›.token"#,
                    #"✗ Token.run(): no value of Token to call it on"#,
                    #"✗ a(_:): no value for a parameter of type Token"#,
                ]
            )
        }

        @Test
        func `an enum is given by its first case without a value, else by one with`() {
            let source = """
                public enum Mode { case fast; case slow(Int) }
                public enum Deep { case deep(Mode) }
                extension Mode { public func run() {} }
                extension Deep { public func run() {} }
                public func a(_ m: Mode, _ d: Deep) {}
                """
            #expect(
                Self.told(source) == [
                    #"Mode.run() makes no allocation => ‹Mode.fast›.run()"#,
                    #"Deep.run() makes no allocation => ‹Deep.deep(‹Mode.fast›)›.run()"#,
                    #"a(_:_:) makes no allocation => a(‹Mode.fast›, ‹Deep.deep(‹Mode.fast›)›)"#,
                ]
            )
        }

        @Test
        func `a type a literal makes is written as one, unless it is generic`() {
            let source = """
                public struct Path: ExpressibleByStringLiteral { public func run() {} }
                public struct List: ExpressibleByArrayLiteral { public func run() {} }
                public struct Pair<T>: ExpressibleByStringLiteral { public func run() {} }
                public func a(_ p: Path, _ l: List) {}
                public func b(_ p: Pair<Int>) {}
                """
            #expect(
                Self.told(source) == [
                    #"Path.run() makes no allocation => ‹"a"›.run()"#,
                    #"List.run() makes no allocation => ‹[]›.run()"#,
                    #"a(_:_:) makes no allocation => a(‹"a"›, ‹[]›)"#,
                    #"✗ Pair.run(): no value of Pair to call it on"#,
                    #"✗ b(_:): no value for a parameter of type Pair<Int>"#,
                ]
            )
        }

        @Test
        func `a static property of the type comes before a static function, and one that returns another type is none`() {
            let source = """
                public struct Kit { public static let one: Kit = .init(1); public static func make(_ a: Int) -> Kit { one }; public func run() {} }
                public struct Kot { public static func make(_ a: Int) -> Kot { .init() }; public func run() {}; public static func make() -> Int { 0 } }
                public func a(_ k: Kit, _ l: Kot) {}
                """
            #expect(
                Self.told(source) == [
                    #"Kit.make(_:) makes no allocation => Kit.make(‹1›)"#,
                    #"Kit.run() makes no allocation => ‹Kit.one›.run()"#,
                    #"Kot.make(_:) makes no allocation => Kot.make(‹1›)"#,
                    #"Kot.run() makes no allocation => ‹Kot.make(‹1›)›.run()"#,
                    #"Kot.make() makes no allocation => Kot.make()"#,
                    #"a(_:_:) makes no allocation => a(‹Kit.one›, ‹Kot.make(‹1›)›)"#,
                ]
            )
        }

        @Test
        func `a value is not made by an initializer that is generic, async, failable or takes a literal's type`() {
            let source = """
                public struct Code { public init(_ value: IntegerLiteralType) {}; public init(name: String) {}; public init?(maybe: Int) {}; public init<T>(any: T) {}; public init(later: Int) async {} }
                public func a(_ c: Code) {}
                """
            #expect(
                Self.told(source) == [
                    #"Code.init(_:) makes no allocation => Code(‹1›)"#,
                    #"Code.init(name:) makes no allocation => Code(name: ‹"a"›)"#,
                    #"Code.init(maybe:) makes no allocation => Code(maybe: ‹1›)"#,
                    #"Code.init(any:) makes no allocation => (Code(any: ‹1›) as Code)"#,
                    #"Code.init(later:) makes no allocation => await Code(later: ‹1›)"#,
                    #"a(_:) makes no allocation => a(‹Code(name: ‹"a"›)›)"#,
                    #"↑ Code.init(name:) grows with its input"#,
                ]
            )
        }

        @Test
        func `a case with the name of a protocol's static member comes after the others`() {
            let source = """
                public protocol Named { static var first: Self { get } }
                extension Named { public static var first: Int { 0 } }
                public enum Kind: Named { case first; case second; public func run() {} }
                public func a(_ k: Kind) {}
                """
            #expect(
                Self.told(source) == [
                    #"Named.first makes no allocation => Kind.first"#,
                    #"Kind.run() makes no allocation => ‹Kind.second›.run()"#,
                    #"a(_:) makes no allocation => a(‹Kind.second›)"#,
                ]
            )
        }

        @Test
        func `a value is made without a platform condition where it can be, also by a throwing initializer`() {
            let source = """
                public struct Kit {
                #if os(Linux)
                public init(linux: Int) {}
                #endif
                public init(all: Bool) {}
                }
                public func a(_ k: Kit) {}
                public struct Kut {
                #if os(Linux)
                public init(linux: Int) throws {}
                #endif
                public init(all: Bool) throws {}
                }
                public func b(_ k: Kut) {}
                """
            #expect(
                Self.told(source) == [
                    #"Kit.init(linux:) makes no allocation => Kit(linux: ‹1›)"#,
                    #"Kit.init(all:) makes no allocation => Kit(all: ‹true›)"#,
                    #"a(_:) makes no allocation => a(‹Kit(all: ‹true›)›)"#,
                    #"Kut.init(linux:) makes no allocation => try? Kut(linux: ‹1›)"#,
                    #"Kut.init(all:) makes no allocation => try? Kut(all: ‹true›)"#,
                    #"b(_:) makes no allocation => b(‹try! Kut(all: ‹true›)›)"#,
                ]
            )
        }

        @Test
        func `a defaulted closure that answers an optional generic is passed`() {
            let source = """
                public struct Box<T> { public init(_ t: T, make: (() -> T?)? = nil) {}; public func map<U>(_ f: (T) -> U = { $0 }, _ g: () -> U? = { nil }) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Box.init(_:make:) makes no allocation => Box<Int>(‹1›, make: { ‹‹1›› })"#,
                    #"Box.map(_:_:) makes no allocation => (‹Box<Int>(‹1›)›.map({ _ in ‹1› }, { ‹‹1›› }) as Swift.Int)"#,
                ]
            )
        }

        @Test
        func `an opaque result is written without its type, any other generic result with it`() {
            let source = """
                public struct Kit { public init() {} ; public func a<T>(_ t: T) -> some Hashable { t }; public func b<T>(_ t: T) -> [some_type] { [] }; public func c<T>(_ t: T) -> any Hashable { t }; public init?<T>(maybe: T) {} }
                """
            #expect(
                Self.told(source) == [
                    #"Kit.init() makes no allocation => Kit()"#,
                    #"Kit.a(_:) makes no allocation => ‹Kit()›.a(‹1›)"#,
                    #"Kit.b(_:) makes at most one allocation => (‹Kit()›.b(‹1›) as [some_type])"#,
                    #"Kit.c(_:) makes no allocation => (‹Kit()›.c(‹1›) as any Hashable)"#,
                    #"Kit.init(maybe:) makes no allocation => ((Kit(maybe: ‹1›)) as Kit?)"#,
                ]
            )
        }

        @Test
        func `a mutating call changes a copy, and each inout argument is a variable`() {
            let source = """
                public struct Kit { public init() {}; public mutating func a(_ x: inout Int, _ y: inout [Int]) {}; public mutating func b() -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Kit.init() makes no allocation => Kit()"#,
                    #"Kit.a(_:_:) makes no allocation => var copy = ‹Kit()›; var argument1 = ‹1›; var argument2 = ‹[1, 2, 3]›; argument2.reserveCapacity(4096); copy.a(&argument1, &argument2)"#,
                    #"Kit.b() makes no allocation => var copy = ‹Kit()›; copy.b()"#,
                    #"↑ Kit.a(_:_:) grows with its input"#,
                ]
            )
        }

        @Test
        func `an ordering is written in the call where the compiler asks for a constant`() {
            let source = """
                public func load(ordering: Load.Ordering) -> Int { requires_constant_orderings() }
                public struct Load { public struct Ordering { public init(_ i: Int) {} } }
                """
            #expect(
                Self.told(source) == [
                    #"load(ordering:) makes no allocation => load(ordering: Load.Ordering(‹1›))"#,
                    #"Load.Ordering.init(_:) makes no allocation => Load.Ordering(‹1›)"#,
                ]
            )
        }

        @Test
        func `an extension of a nested type does not see the type beside it`() {
            let source = """
                public struct Outer<A> { public init(_ a: A) {} }
                extension Outer { public struct Leaf { public init() {} } ; public struct Inner<B> { public init(_ b: B) {} } }
                extension Outer.Inner { public func e(_ l: Leaf) -> Int { 0 } }
                """
            #expect(
                Self.told(source) == [
                    #"Outer.init(_:) makes no allocation => Outer<Int>(‹1›)"#,
                    #"Outer.Leaf.init() makes no allocation => Outer<Int>.Leaf()"#,
                    #"Outer.Inner.init(_:) makes no allocation => Outer<Int>.Inner<Int>(‹1›)"#,
                    #"✗ Outer.Inner.e(_:): no value for a parameter of type Leaf"#,
                ]
            )
        }

        @Test
        func `a name two types nest is the one of the type it is written in, and outside both no type's`() {
            let source = """
                public enum One { public struct Item { public init(a: Int) {} } }
                public enum Two { public struct Item { public init(b: Int) {} } }
                extension Two { public static func run(_ i: Item) -> Int { 0 } }
                public func a(_ i: Item) {}
                """
            #expect(
                Self.told(source) == [
                    #"One.Item.init(a:) makes no allocation => One.Item(a: ‹1›)"#,
                    #"Two.Item.init(b:) makes no allocation => Two.Item(b: ‹1›)"#,
                    #"Two.run(_:) makes no allocation => Two.run(‹Two.Item(b: ‹1›)›)"#,
                    #"✗ a(_:): no value for a parameter of type Item"#,
                ]
            )
        }

        @Test(
            arguments: [
                ("Int", "no allocation"), ("String", "at most one allocation"), (" Swift.String ", "at most one allocation"),
                ("[Int]", "at most one allocation"), ("[[Int]]", "at most 2 allocations"), ("[Int: [[Int]]]", "at most 3 allocations"),
                ("[String]", "at most one allocation"), ("[Int].Index", "at most one allocation"), ("Mirror", "at most 4 allocations"),
                ("Array<Int>", "at most one allocation"), ("ContiguousArray<Int>", "at most one allocation"), ("Set<Int>", "at most one allocation"),
                ("Dictionary<Int, Int>", "at most one allocation"), ("String?", "at most one allocation"), ("Optional<[Int]>", "at most one allocation"),
                ("Result<String, Swift.Never>", "at most one allocation"), ("(String, name: [Int], Bool)", "at most 2 allocations"),
                ("(a: String, b_2: Int)", "at most one allocation"), ("(Int) -> String", "no allocation"), ("ArraySlice<Int>", "no allocation"),
                ("((A) -> B, String)", "at most one allocation"), ("([Int], (String, String))", "at most 3 allocations"), ("(A), (B)", "no allocation"),
            ]
        )
        func `a result expects an allocation for each collection and string it is made of`(result: Swift.String, bound: Swift.String) {
            #expect(Self.plan("public func f() -> \(result) { x }").calls.map(\.test) == ["f() makes \(bound)"])
        }

        @Test
        func `three calls of one name are told apart by a number`() {
            let source = "public func f(_ a: Int) {}\npublic func f(_ a: Bool) {}\npublic func f(_ a: Double) {}"
            #expect(Self.plan(source).calls.map(\.test) == ["f(_:) makes no allocation", "f(_:) makes no allocation 2", "f(_:) makes no allocation 3"])
        }

        @Test(
            arguments: [
                ("String", "Swift.String"), ("[Int: Kit.Int]", "[Swift.Int: Kit.Int]"), ("Swift::Int", "Swift::Int"), ("Swift.Int", "Swift.Int"),
                ("`Int`", "`Int`"), ("Int::Kit", "Int::Kit"), ("IntKit", "IntKit"), ("Int8", "Swift.Int8"), ("1Int", "1Swift.Int"), ("`A Int`.Int", "`A Int`.Int"),
                ("_Int, Int", "_Int, Swift.Int"), ("", ""), ("Int:", "Swift.Int:"),
            ]
        )
        func `a standard name that stands alone is written with its module`(type: Swift.String, qualified: Swift.String) {
            #expect(Source.Swift.qualified(type) == qualified)
        }

        @Test
        func `the values of a call are told in full, and by a digest when they are long`() throws {
            let source = "public func f(_ a: Kit, _ b: (Int, Bool)) {}"
            func values(_ expression: Swift.String) -> Swift.String? {
                Source.Swift.plan(Source.Swift.declarations(in: source), types: .init(values: ["Kit": expression]), vocabulary: .sample).calls.first?.values
            }
            #expect(values("try! M::Kit(1)") == "; Kit(1): Kit; (1: Int, true: Bool)")
            let long = try #require(values(Swift.String(repeating: "a", count: 1020)))
            #expect(long == "; f813d38685a455; (1: Int, true: Bool)")
            let digest = try #require(values(Swift.String(repeating: "a", count: 1019)))
            #expect(digest == "; " + Swift.String(repeating: "a", count: 1019) + ": Kit; (1: Int, true: Bool)")
        }

        @Test
        func `a value of ten others tells each by its own name`() {
            let list = (1...11).map { "T\($0)" }
            let source = "public func f(_ a: (\(list.joined(separator: ", ")))) {}"
            let types = Source.Swift.Types(values: Swift.Dictionary(uniqueKeysWithValues: list.map { ($0, "\($0)()") }))
            let told = Source.Swift.plan(Source.Swift.declarations(in: source), types: types, vocabulary: .sample).calls.first?.values
            #expect(told == "; (" + list.map { "\($0)(): \($0)" }.joined(separator: ", ") + ")")
        }

        @Test
        func `a value stated by hand is taken by the end of its name when one alone has it`() {
            func expression(_ values: [Swift.String: Swift.String], _ type: Swift.String = "Box") -> Swift.String? {
                Source.Swift.plan(Source.Swift.declarations(in: "public func f(_ a: \(type)) {}"), types: .init(values: values), vocabulary: .sample).values.first?.expression
            }
            #expect(expression(["Kit.Box": "Kit.Box(1)"]) == "Kit.Box(1)")
            #expect(expression(["Kit.Box": "Kit.Box(1)", "Mall.Box": "Mall.Box(1)"]) == nil)
            #expect(expression(["Kit.Box": "Kit.Box(1)", "Mall.Box": "Mall.Box(1)"], "Mall.Box") == "Mall.Box(1)")
            #expect(expression(["Kit.Box": "Kit.Box(1)"], "Mall::Box") == nil)
        }

        @Test
        func `a value of a lower module is made there, and each module it needs is imported`() throws {
            let lower = """
                public struct Op { public func run() {} }
                extension Op { public struct Path: ExpressibleByStringLiteral { public func run() {} } }
                public struct Holder { public init() {}; public var op: Op { .init() } }
                public struct Key { public init(_ size: Int) throws {} }
                """
            func plan(_ type: Swift.String) -> Source.Swift.Plan {
                Source.Swift.plan(Source.Swift.declarations(in: "public func f(_ a: \(type)) {}"), types: .known(in: lower, module: "Lower"), vocabulary: .sample)
            }
            #expect(plan("Op").values.map(\.expression) == ["Holder()", "Self.value1.op"])
            #expect(plan("Key").values.map(\.expression) == ["1", "try! Key(Self.value1)"])
            #expect(plan("Path").values.map(\.expression) == ["\"a\""])
            #expect(plan("Path").values.map(\.type) == ["Op.Path"])
            for type in ["Op", "Key", "Path"] { #expect(plan(type).imports == ["Lower"]) }
        }

        @Test
        func `a throwing initializer that was spent is passed over for the next, then for a longer list`() throws {
            let source = """
                public struct Seed { public init(_ bytes: [UInt8]) throws {}; public init(name: String) throws {} }
                public func a(_ s: Seed) {}
                """
            let declarations = Source.Swift.declarations(in: source)
            var spent: Swift.Set<Swift.String> = []
            var expressions: [Swift.String] = []
            while let value = Source.Swift.plan(declarations, types: Source.Swift.types(in: source), vocabulary: .sample, spent: spent).values.last(where: { $0.type == "Seed" }) {
                let values = Source.Swift.plan(declarations, types: Source.Swift.types(in: source), vocabulary: .sample, spent: spent).values
                expressions.append(values.reversed().reduce(value.expression) { $0.replacing("Self.\($1.name)", with: $1.expression) })
                #expect((value.maker == nil) == (expressions.count == 4))
                guard let maker = value.maker else { break }
                #expect(spent.insert(maker).inserted)
            }
            #expect(
                expressions == [
                    "try! Seed([1, 2, 3])", "try! Seed(name: \"a\")", "try! Seed(Swift.Array(repeating: 1, count: 32))",
                    "try! Seed(Swift.Array(repeating: 1, count: 64))",
                ]
            )
        }

        @Test
        func `a value built from no argument names what asks for another, and is then built from an argument`() {
            let source = """
                public struct Big { public init() {}; public init(_ value: Int) {} }
                public func divide(by divisor: Big) {}
                """
            let declarations = Source.Swift.declarations(in: source)
            let types = Source.Swift.types(in: source)
            let first = Source.Swift.plan(declarations, types: types, vocabulary: .sample)
            #expect(first.values.filter { $0.bare != nil }.map(\.expression) == ["Big()"])
            let again = Source.Swift.plan(declarations, types: types, vocabulary: .sample, spent: Swift.Set(first.values.compactMap(\.bare)))
            let call = again.calls.first { $0.expression.hasPrefix("divide(") }
            #expect(again.values.filter { call?.uses.contains($0.name) == true }.map(\.type) == ["Big"])
            #expect(again.values.filter { call?.uses.contains($0.name) == true }.allSatisfy { $0.expression != "Big()" && $0.bare == nil })
        }

        @Test
        func `a generic type written with nothing but a variadic function of it has no value`() {
            let source = "public struct Box<T> { public init(_ t: T) {} }\npublic func a(_ p: (Int, (Box<Int>...) -> Int)) {}"
            #expect(Self.told(source).last == "✗ a(_:): no value for a parameter of type (Int, (Box<Int>...) -> Int)")
        }

        @Test
        func `a fourth protocol whose types all have the call already is listed`() {
            let source = """
                public protocol A {}; public protocol B {}; public protocol C {}
                extension A { public var size: Int { 0 } }
                extension B { public var size: Int { 0 } }
                extension C { public var size: Int { 0 } }
                public struct X: A, C { public init() {} }
                public struct Y: B, C { public init() {} }
                """
            #expect(Self.told(source).last == "✗ C.size: its call is the same as another declaration's, and no standard type tells them apart A.size")
        }

        @Test
        func `an element that is a later parameter without a requirement waits for it`() {
            #expect(Self.plan("public func f<S: Sequence, T>(_ s: S, _ t: T) where S.Element == T {}").calls.map(\.expression) == ["f(Self.value2, Self.value1)"])
        }

        static func value(_ type: Swift.String, _ source: Swift.String) -> Swift.String? {
            told("public func f(_ a: \(type)) {}\n" + source).first.flatMap { line in
                line.firstRange(of: "f(_:) makes no allocation => f(‹").map { Swift.String(line[$0.upperBound...].dropLast(2)) }
            }
        }

        @Test
        func `a generic type whose argument is a standard collection meets what that collection conforms to`() {
            let box = "public struct Box<T> {}\npublic protocol P {}\npublic protocol Q {}\nextension Int: Q {}\nextension Box where T: P { public init(p: Int) {} }\n"
            #expect(Self.value("Box<Array<Int>>", box + "extension Array: P where Element == Int {}") == "Box<Array<Int>>(p: ‹1›)")
            let contiguous = box + "extension ContiguousArray: P where Element: Q {}"
            #expect(Self.value("Box<ContiguousArray<Int>>", contiguous) == "Box<ContiguousArray<Int>>(p: ‹1›)")
            #expect(Self.value("Box<ContiguousArray<Bool>>", contiguous) == nil)
            #expect(Self.value("Box<ContiguousArray<Unknown>>", contiguous) == nil)
        }

        @Test
        func `a type generic over a sequence without a stated element is given one of numbers`() {
            let source = "public protocol P {}\npublic struct Feed<S: AsyncSequence>: P { public init() {} }"
            #expect(Self.told("public func f<T: P>(_ t: T) {}\n" + source).first == "f(_:) makes no allocation => f(‹Feed<Counted_Sequence<Int, Never>>()›)")
        }

        @Test
        func `a type generic over a collection no standard one is has no value`() {
            let source = "public protocol P {}\npublic struct Feed<S: Collection>: P where S.Element == Int, S.Index == Bool { public init() {} }"
            #expect(Self.told("public func f<T: P>(_ t: T) {}\n" + source).contains("✗ f(_:): no known type conforms to P"))
        }

        @Test
        func `an array that conforms twice through one protocol keeps the condition both state`() {
            let source = """
                public func f<T: P>(_ t: T) {}
                public protocol P {}; public protocol Q: P {}; public protocol H {}
                extension Bool: H {}
                extension Array: P where Element: H {}
                extension Array: Q where Element: H {}
                """
            #expect(Self.told(source).first == "f(_:) makes no allocation => f(‹[‹true›]›)")
        }

        @Test
        func `an alias nested in a type of another module is what it names, and the inner of two parameters counts`() {
            #expect(Self.value("Other.Box<Int>.One", "extension Other.Box { public typealias One = Bool }") == "‹true›")
            let nested = "public struct Outer<T> { public struct Inner<T> { public typealias One = T } }"
            #expect(Self.value("Outer<Int>.Inner<Bool>.One", nested) == "‹true›")
        }

        @Test
        func `a type nested deep in a generic one still sees the namespace around it`() {
            let source = """
                extension Kit.Box.Inner { public func a(_ i: Item) -> Int { 0 } }
                public enum Kit { public struct Item { public init() {} }; public struct Box<T> { public struct Inner<U> { public init(_ u: U) {} } } }
                """
            #expect(Self.told(source).first == "Kit.Box.Inner.a(_:) makes no allocation => ‹Kit.Box<Int>.Inner<Int>(‹1›)›.a(‹Kit.Item()›)")
        }

        @Test
        func `a literal's type of another module needs no member that this build has`() {
            let lower = "public struct Path: ExpressibleByStringLiteral {\n#if false\npublic func run() {}\n#endif\n}"
            let types = Source.Swift.Types.known(in: lower, module: "Lower", traits: ["Fast"])
            let plan = Source.Swift.plan(Source.Swift.declarations(in: "public func f(_ a: Path) {}"), types: types, vocabulary: .sample)
            #expect(plan.values.map(\.expression) == ["\"a\""])
            #expect(plan.imports == ["Lower"])
        }

        @Test
        func `a nested value of a generic type is lent with its argument, and of none without one`() {
            let source = """
                public struct Shelf { public init() {} }
                public struct Box<T> { public init(_ t: T) {}; public var op: Op { .init() } }
                extension Box { public struct Op { public func run() {} } }
                """
            #expect(Self.value("Box<Shelf>.Op", source) == "‹Box<Shelf>(‹Shelf()›)›.op")
            #expect(Self.value("Box.Op", source) == nil)
        }

        @Test
        func `an array that a call changes has room made before the count, a set not`() {
            let plan = Self.plan("public func f(_ a: inout Array<Int>, _ b: inout Set<Int>) {}")
            #expect(plan.calls.first?.setup == ["var argument1 = Self.value2; argument1.reserveCapacity(4096)", "var argument2 = Self.value3"])
        }

        @Test
        func `a call uses the values of its closures and of its receiver`() throws {
            let plan = Self.plan(
                "public func f(_ a: () -> Int) {}\npublic func g(_ o: Op) {}\npublic struct Op { public func run() {} }\npublic struct Holder { public init() {}; public var op: Op { x } }"
            )
            #expect(plan.calls.first?.uses == ["value1"])
            let holder = try #require(plan.values.first { $0.type == "Holder" })
            #expect(plan.values.first { $0.type == "Op" }?.uses == [holder.name])
        }

        @Test
        func `a labeled default is passed until it tells the overload from its rival, and no further`() {
            let source = "public func f(a: Int = 0, b: Int = 0, x: Int) {}\npublic func f(_ c: Int = 0, x: Int) {}"
            #expect(Self.told(source).first == "f(a:b:x:) makes no allocation => f(a: ‹1›, x: ‹1›)")
        }

        @Test
        func `an extension of a generic type with its argument is called on that type`() {
            let source = "extension Box<String> { public func a() -> Int { 0 } }\npublic struct Box<T> { public init(_ t: T) {} }"
            #expect(Self.told(source).first == "Box<String>.a() makes no allocation => ‹Box<String>(‹\"a\"›)›.a()")
        }

        @Test
        func `a parameter meets the requirement of the second place of a type written into another`() {
            let source = """
                public func f<T>(_ b: Pair<Box<T>, T>) {}
                public protocol P {}; public protocol Q {}
                extension Int: Q {}
                extension Bool: P {}
                public struct Box<A: Q> { public init(_ a: A) {} }
                public struct Pair<A, B: P> { public init(_ b: B) {} }
                """
            #expect(Self.told(source).contains("✗ f(_:): no known type conforms to P & Q"))
        }

        @Test
        func `a protocol is met through the protocols its conformer's inherit, and beside a standard one`() {
            let deep = "public protocol A {}; public protocol B: A {}; public protocol C: B {}; public protocol D: C {}\npublic struct Kit: D { public init() {} }"
            #expect(Self.told("public func f<T: A>(_ t: T) {}\n" + deep).first == "f(_:) makes no allocation => f(‹Kit()›)")
            let hashable = "public protocol P {}\npublic struct Kot: P { public init() {} }\npublic struct Kit: P, Hashable { public init() {} }"
            #expect(Self.told("public func f<T: P & Hashable>(_ t: T) {}\n" + hashable).first == "f(_:) makes no allocation => f(‹Kit()›)")
            #expect(Self.told("public func f<T: P & Hashable>(_ t: T) {}\npublic protocol P {}\nextension Int: P {}").first == "f(_:) makes no allocation => f(‹1›)")
        }

        @Test
        func `a protocol nothing here declares has no type, though one here conforms to it`() {
            #expect(Self.told("public func f<T: Foreign>(_ t: T) {}\npublic struct Kit: Foreign { public init() {} }").contains("✗ f(_:): no known type conforms to Foreign"))
        }

        @Test
        func `an array of an opaque type is written without a type`() {
            #expect(Self.plan("public func f<T>(_ t: T) -> [some Hashable] { [t] }").calls.map(\.expression) == ["f(Self.value1)"])
        }

        @Test
        func `an existential is not made of a type that takes it, nor lost to the type that does`() {
            let source = "public protocol P {}\npublic struct X: P { public init(_ p: any P) {} }\npublic struct Y: P { public init() {} }"
            #expect(Self.value("any P", source) == "‹Y()›")
            #expect(Self.told("public func f<T: Q>(_ t: T) {}\npublic protocol Q {}\nextension X: Q {}\n" + source).first == "f(_:) makes no allocation => f(‹X(‹‹Y()››)›)")
        }

        @Test
        func `the first call of a plan already knows the names two types share and the members protocols have`() {
            let shared =
                "extension Two { public static func run(_ i: Item) -> Int { 0 } }\npublic enum One { public struct Item { public init(a: Int) {} } }\npublic enum Two { public struct Item { public init(b: Int) {} } }"
            #expect(Self.told(shared).first == "Two.run(_:) makes no allocation => Two.run(‹Two.Item(b: ‹1›)›)")
            let named = "public protocol Named {}\nextension Named { public static var first: Int { 0 } }\npublic enum Kind: Named { case first; case second; public func run() {} }"
            #expect(Self.value("Kind", named) == "Kind.second")
        }

        @Test
        func `a value offered by another module's extension imports that module`() {
            let lower = "public struct Op { public func run() {} }\npublic struct Holder { public init() {} }\npublic struct Key { public func run() {} }\npublic struct Lent { public func run() {} }"
            let upper = "extension Op { public init(b: Int) {} }\nextension Key { public init(b: Int) throws {} }\nextension Holder { public var lent: Lent { x } }"
            var types = Source.Swift.Types.known(in: lower, module: "Lower")
            types.merge(.known(in: upper, module: "Upper"))
            for type in ["Op", "Key", "Lent"] {
                #expect(Source.Swift.plan(Source.Swift.declarations(in: "public func f(_ a: \(type)) {}"), types: types, vocabulary: .sample).imports == ["Lower", "Upper"])
            }
        }

        @Test
        func `a static property lends a value before a property of an instance`() {
            let source = "public struct Op { public func run() {} }\npublic struct Holder { public init() {}; public var op: Op { x }; public static var one: Op { x } }"
            #expect(Self.value("Op", source) == "Holder.one")
        }

        @Test(arguments: ["[Node]", "[String: Node]", "[[String: Node]]", "Array<Node>"])
        func `a type that holds a collection of itself is made with an empty one`(held: Swift.String) {
            let source = """
                public struct Node {
                    public init(children: \(held)) {}
                    public func visit() {}
                }
                public struct Root {
                    public init(node: Node) {}
                    public func walk() {}
                }
                public enum Kit {
                    public static func grow(_ nodes: \(held)) {}
                }
                """
            let plan = Self.plan(source)
            #expect(plan.refusals.isEmpty)
            #expect(
                Swift.Set(plan.calls.map(\.declaration)) == ["Node.init(children:)", "Node.visit()", "Root.init(node:)", "Root.walk()", "Kit.grow(_:)"]
            )
            #expect(plan.values.contains { $0.expression == (held == "[String: Node]" || held == "[[String: Node]]" ? "[:]" : "[]") })
        }

        @Test(arguments: [
            ("[Node?]", "[]"), ("[[[[[[[[[[[[Node]]]]]]]]]]]]", "[]"), ("[Array<Array<Array<Array<Array<Array<Array<Array<Node>>>>>>>>]", "[]"),
            ("Dictionary<String, Node>", "[:]"), ("KeyValuePairs<String, Node>", "[:]"), ("Set<Node>", "[]"),
        ])
        func `an empty collection stands for one of the type itself however it is nested`(held: Swift.String, empty: Swift.String) {
            let source = "public struct Node: Hashable {\n public init(children: \(held)) {}\n public func visit() {}\n}"
            let plan = Self.plan(source)
            #expect(plan.calls.contains { $0.declaration == "Node.visit()" }, "\(plan.refusals)")
            #expect(plan.values.contains { $0.expression == empty }, "\(plan.values.map(\.expression))")
        }

        @Test
        func `a type whose initializer takes a closure of a type that cannot be made has no value`() {
            let source = "public struct Node { public init(make: () -> Gone) {} }\npublic func f(_ node: Node) {}"
            #expect(Self.told(source).contains { $0.hasPrefix("✗ f(_:)") }, "\(Self.told(source))")
        }

        @Test(arguments: ["[Box<Node>]", "Range<Node>", "(Int, Gone)", "() -> Gone", "[Int: Int: Int]"])
        func `a type that holds itself in no collection, or one that cannot be made, has no value`(held: Swift.String) {
            let source = "public struct Box<T> {}\npublic struct Node { public init(children: \(held)) {} }"
            #expect(Self.told(source).allSatisfy { $0.hasPrefix("✗ ") }, "\(Self.told(source))")
        }

        @Test
        func `an uploaded file is made with a name and one octet, from the modules that declare it`() {
            let source = "public enum HTTP { public enum Body { public enum Multipart { public struct File {} } } }\npublic func f(_ a: HTTP.Body.Multipart.File) {}"
            #expect(Self.told(source).contains(#"f(_:) makes no allocation => f(‹HTTP.Body.Multipart.File(name: "a", content: [Byte(bitPattern: 0x61)])›)"#), "\(Self.told(source))")
            #expect(Swift.Set(Self.plan(source).imports).isSuperset(of: ["Byte", "HTTP", "HTTP_Router", "HTTP_Router_Multipart"]))
        }

        @Test
        func `a type with a known text that no initializer takes is made from another, and one that takes it without a condition comes first`() {
            let bytes = "public enum Email { public struct Address { public init(_ bytes: [UInt8]) throws {} } }\npublic func f(_ a: Email.Address) {}"
            #expect(Self.told(bytes).contains("f(_:) makes no allocation => f(‹try! Email.Address(‹[1, 2, 3]›)›)"), "\(Self.told(bytes))")
            var types = Source.Swift.Types.known(in: "public enum Email { public struct Address {} }", module: "Lower")
            types.merge(.known(in: "#if os(Linux)\nextension Email.Address { public init(_ text: String) throws {} }\n#endif", module: "Gated"))
            types.merge(.known(in: "extension Email.Address { public init(_ text: String) throws {} }", module: "Upper"))
            let plan = Source.Swift.plan(Source.Swift.declarations(in: "public func f(_ a: Email.Address) {}"), types: types, vocabulary: .sample)
            #expect(plan.imports.contains("Upper"), "\(plan.imports)")
        }

        @Test
        func `an empty collection made while building a type is not given to a call that can have an element`() {
            let source = "public struct Node { public init(children: [Node]) {} }\npublic enum Kit { public static func grow(_ nodes: [Node]) {} }"
            #expect(
                Self.told(source).filter { $0.hasPrefix("Kit.") } == ["Kit.grow(_:) makes no allocation => Kit.grow(‹[‹Node(children: ‹[]›)›]›)"]
            )
        }

        @Test
        func `a constructor that needs no value of its own type is taken before one that does`() {
            let source = "public indirect enum Tree { case branch([Tree]); case leaf(Int); public func run() {} }"
            #expect(Self.value("Tree", source) == "Tree.leaf(‹1›)")
        }

        @Test
        func `a type is a literal's through a protocol of its own`() {
            #expect(Self.value("Path", "public protocol Named: ExpressibleByStringLiteral {}\npublic struct Path: Named { public func run() {} }") == "\"a\"")
        }

        @Test
        func `a generic type nested in an array's is made as its own`() {
            let source = "extension Array { public struct Chunk<T> { public init(_ t: T) {} } }"
            #expect(Self.value("Array<Array<Int>>.Chunk<Bool>", source) == "Array<Array<Int>>.Chunk<Bool>(‹true›)")
            #expect(Self.value("Array<Array<Int>>", source) == "[‹[‹1›]›]")
        }

        @Test
        func `a conformer's second parameter is chosen to fit its first`() {
            let source = "public protocol P {}\npublic struct Two<A: Hashable, B: Collection>: P where B.Element == A { public init() {} }"
            #expect(Self.told("public func f<T: P>(_ t: T) {}\n" + source).first == "f(_:) makes no allocation => f(‹Two<Int, Array<Int>>()›)")
        }

        @Test
        func `a member written inside a namespace's generic type reads the namespace's type as it is`() {
            let source = "public enum Kit { public struct Item { public init() {} }; public struct Box<T> { public func a(_ i: Item) -> Int { 0 }; public init(_ t: T) {} } }"
            #expect(Self.told(source).contains("Kit.Box.a(_:) makes no allocation => ‹Kit.Box<Int>(‹1›)›.a(‹Kit.Item()›)"))
        }

        @Test
        func `a nested type given the argument of the type around it is not lent`() {
            let source = "public struct Box<T> { public init(_ t: T) {}; public var op: Op { .init() } }\nextension Box { public struct Op { public func run() {} } }"
            #expect(Self.value("Op<Int>", source) == nil)
        }
    }
#endif
