#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Declaration Tests` {
        typealias Declaration = Source.Swift.Declaration

        static func identities(_ source: Swift.String) -> [Swift.String] {
            Source.Swift.declarations(in: source).map(\.identity)
        }

        @Test(
            arguments: [
                ("true", true), ("false", false), ("SHADER", nil), ("!false", true), ("!SHADER", nil), ("false || false", false),
                ("false || SHADER", nil), ("SHADER || true", true), ("true && true", true), ("true && SHADER", nil), ("SHADER && false", false),
                ("false && true || true", true), ("true || false && false", true), ("(false || true) && true", true), ("os(Linux) || true", true),
                ("canImport(Kit, _version: (1)) || true", true), ("hasFeature(A) && false", false), ("_true || false", nil), ("", nil),
                ("os(Linux", nil), ("(true", true),
            ] as [(Swift.String, Swift.Bool?)]
        )
        func `a condition holds as far as its literals decide it`(condition: Swift.String, holds: Swift.Bool?) {
            #expect(Declaration.holds(condition) == holds)
        }

        @Test(
            arguments: [
                ("arch(x86_64)", true), ("targetEnvironment(simulator)", true), ("hasFeature(Lifetimes) && os(Linux)", true), ("", false),
                ("canImport(Kit, _version: 5)", false), ("os(Linux", false), ("os(Linux) && true", false), ("os(Linux) && FAST", false),
            ]
        )
        func `a condition is the platform's when each test in it is`(condition: Swift.String, isPlatform: Swift.Bool) {
            #expect(Declaration.isPlatform(condition) == isPlatform)
        }

        @Test
        func `a trait that is on reads as true, and a condition that names another name is no platform's`() {
            #expect(Declaration.platform("Fast && os(Linux)", enabling: ["Fast"]) == "true && os(Linux)")
            #expect(Declaration.platform("Fast", enabling: ["Fast"]) == "true")
            #expect(Declaration.platform("Fast && Slow", enabling: ["Fast"]) == nil)
            #expect(Declaration.platform("Fast(1) && os(Linux)", enabling: ["Fast"]) == nil)
            #expect(Declaration.platform("trueish", enabling: []) == nil)
            #expect(Declaration.platform("false || os(Linux)", enabling: []) == "false || os(Linux)")
        }

        @Test
        func `a declaration's condition may name flags only when they are asked for`() {
            let source = "extension Kit {\n#if FAST_2 && os(Linux)\npublic func a() {}\n#elseif swift(>=6)\npublic func b() {}\n#endif\n}"
            #expect(Source.Swift.declarations(in: source, flags: .accepted).map(\.condition) == ["(FAST_2 && os(Linux))", "!(FAST_2 && os(Linux))"])
            #expect(Source.Swift.declarations(in: source).map(\.condition) == [nil, nil])
        }

        @Test
        func `an identity ends where its clause begins`() {
            #expect(Declaration.signature(of: "Kit.run(_:T) where T:A") == "Kit.run(_:T)")
            #expect(Declaration.signature(of: "Kit.run(_:T)") == "Kit.run(_:T)")
        }

        @Test
        func `an identity spells types without spaces, backticks and any`() {
            let source = """
                extension Kit {
                    public func a(_ value: (any Error)?, many: [any Error]) {}
                    public func b(_ value: (any (A) -> B)?, _ other: (any Error)) {}
                    public func c(_ company: Company, `in` place: inout `Type`) {}
                    public static func d(_ value: Int) where T == Int, S: A & B {}
                    public static var e: Int { 0 }
                    public static subscript(_ place: Int) -> Int { 0 }
                    public static func + (lhs: Kit, rhs: inout Int) -> Kit { lhs }
                    public static prefix func - (value: Kit) -> Kit { value }
                    public static postfix func ++ (value: Kit) -> Kit { value }
                }
                """
            #expect(
                Self.identities(source) == [
                    "Kit.a(_:Error?,many:[Error])", "Kit.b(_:((A)->B)?,_:(Error))", "Kit.c(_:Company,in:inoutType)",
                    "static Kit.d(_:Int) where S:A&B,T==Int", "static Kit.e", "static Kit.subscript(_:Int)", "Kit.+(_:Kit,_:inoutInt)",
                    "Kit.prefix-(_:Kit)", "Kit.postfix++(_:Kit)",
                ]
            )
        }

        @Test
        func `a case is identified by the labels and types of what it holds`() {
            let source = "extension Kit { public enum Mode { case fast, slow(Int, by: String) } }"
            #expect(Self.identities(source) == ["Kit.Mode.fast", "Kit.Mode.slow(_:Int,by:String)"])
            #expect(Source.Swift.declarations(in: source).map(\.labels) == ["Kit.Mode.fast", "Kit.Mode.slow(_:by:)"])
        }

        @Test
        func `an initializer of one literal is a literal's`() {
            let source = """
                extension Kit {
                    public init(stringLiteral value: String) {}
                    public init(name: String) {}
                    public init(stringLiteral value: String, name: String) {}
                    public func read(stringLiteral: String) {}
                }
                """
            #expect(Source.Swift.declarations(in: source).map(\.isLiteral) == [true, false, false, false])
        }
    }
#endif
