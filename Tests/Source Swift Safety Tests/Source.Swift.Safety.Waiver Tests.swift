#if SwiftSyntax
    import Path
    import Source
    import Source_Identity
    internal import Source_Swift
    import Source_Swift_Safety
    import Testing

    @Suite
    struct `Source.Swift.Safety.Waiver Tests` {
        static func places(_ text: Swift.String, path: Path::Path = "Sources/A/A.swift") -> [Source.Swift.Safety.Waiver] {
            Source.Swift.Safety.Waiver.places(in: [.init(path: path, text: text)])
        }

        static func kinds(_ text: Swift.String, path: Path::Path = "Sources/A/A.swift") -> [Source.Swift.Safety.Waiver.Kind] {
            places(text, path: path).map(\.kind)
        }

        @Test
        func `an unchecked conformance of a type and of an extension is listed`() {
            #expect(Self.kinds("final class A: @unchecked Sendable {}") == [.unchecked])
            #expect(Self.kinds("extension A: @retroactive @unchecked Swift.Sendable {}") == [.unchecked])
            #expect(Self.kinds("struct A: UnsafeSendable {}") == [.unchecked])
            #expect(Self.kinds("extension A: @unchecked BitwiseCopyable {}").isEmpty)
        }

        @Test
        func `words in comments, strings and disabled code are no opt-out`() {
            let text = """
                // @unchecked Sendable nonisolated(unsafe) assumeIsolated
                let message = "@unchecked Sendable, nonisolated(unsafe), @preconcurrency, unsafeBitCast"
                nonisolated struct A: Sendable {}
                #if false
                    final class B: @unchecked Sendable {}
                #endif
                """
            #expect(Self.kinds(text).isEmpty)
        }

        @Test
        func `an unsafe isolation modifier is listed on a global, a member and a local`() {
            let text = """
                nonisolated(unsafe) var global = 0
                struct A { nonisolated(unsafe) static var shared = 0 }
                func f() { nonisolated(unsafe) let value = 0 }
                """
            #expect(Self.places(text).map(\.subject) == ["global", "A", "func f"])
        }

        @Test
        func `preconcurrency is listed on an import, a declaration and a conformance`() {
            let text = """
                @preconcurrency import Dispatch
                @preconcurrency public func f(_ body: @Sendable () -> Void) {}
                extension A: @preconcurrency P {}
                """
            #expect(Self.kinds(text) == [.preconcurrency, .preconcurrency, .preconcurrency])
        }

        @Test
        func `an isolation assumption is listed where it is called, not where it is declared`() {
            let text = """
                func f() { MainActor.assumeIsolated { g() } }
                extension Executor { func assumeIsolated() {} }
                extension Actor2 { func h() { assumeIsolated { _ in } } }
                func i() { _assumeIsolated(isolation) { _ in } }
                """
            #expect(Self.places(text).map(\.line) == [1, 3, 4])
        }

        @Test
        func `a bit cast to a function type or a Sendable type is listed`() {
            let text = """
                typealias Handler = @Sendable () -> Void
                func f(_ x: Int) {
                    _ = unsafeBitCast(x, to: (() -> Void).self)
                    _ = unsafeBitCast(x, to: Handler.self)
                    _ = unsafeBitCast(x, to: (any P & Sendable).self)
                    _ = Swift.unsafeBitCast(x, to: (@Sendable (Int) -> Void)?.self)
                    _ = unsafeBitCast(x, to: (@convention(c) (Int32) -> Void).self)
                    _ = unsafeBitCast(x, to: UnsafePointer<() -> Void>.self)
                    _ = unsafeBitCast(x, to: UInt.self)
                }
                """
            #expect(Self.places(text).map(\.line) == [3, 4, 5, 6])
        }

        @Test
        func `the unsafe attributes are listed`() {
            let text = """
                @_unsafeInheritExecutor func f() async {}
                func g(@_unsafeSendable _ body: () -> Void) {}
                """
            #expect(Self.kinds(text) == [.attribute, .attribute])
        }

        @Test
        func `a manifest that leaves the check off is listed`() {
            let text = """
                // swift-tools-version: 6.4
                let a = [.swiftLanguageMode(.v5), .unsafeFlags(["-strict-concurrency=minimal"])]
                let p = Package(name: "a", swiftLanguageModes: [.v5])
                let q = Package(name: "a", swiftLanguageModes: [.v5, .v6])
                let b = [.swiftLanguageMode(.v6), .unsafeFlags(["-Ounchecked"])]
                """
            #expect(Self.kinds(text, path: "Package.swift") == [.mode, .flag, .mode])
            #expect(Self.kinds("// swift-tools-version: 5.9\n", path: "Package.swift") == [.mode])
            #expect(Self.kinds(text).isEmpty)
        }

        @Test
        func `a macro that writes an opt-out is listed`() {
            let text = """
                import SwiftSyntaxMacros
                func expansion() -> Swift.String { "extension A: @unchecked Sendable {}" }
                """
            #expect(Self.kinds(text) == [.template])
        }

        @Test
        func `a function in a generic argument ends no angle bracket, so the extension's text is bound`() {
            func places(_ body: Swift.String) -> [Source.Swift.Safety.Waiver] {
                Self.places("extension Box<(Int) -> Void, [A<B>]>: @unchecked Sendable { \(body) }")
            }
            #expect(places("").map(\.subject) == ["Box"])
            #expect(places("").first?.identity.digest != places("func f() {}").first?.identity.digest)
            let nested = Self.places("extension `Outer`.Inner<A> { nonisolated(unsafe) static var x = 0 }")
            #expect(nested.map(\.subject) == ["Outer.Inner"])
        }

        @Test(arguments: ["\n", "\r\n", "\r"])
        func `a place tells its own line, whichever way lines end`(end: Swift.String) {
            let places = Self.places(["struct A {}", "  final class B: @unchecked Sendable {}  ", "struct C {}"].joined(separator: end))
            #expect(places.map(\.line) == [2])
            #expect(places.map(\.text) == ["final class B: @unchecked Sendable {}"])
        }

        @Test
        func `code under a condition that may hold is read`() {
            #expect(Self.kinds("#if os(macOS)\nfinal class B: @unchecked Sendable {}\n#else\n@preconcurrency import A\n#endif") == [.unchecked, .preconcurrency])
        }

        @Test
        func `an opt-out outside a type's conformances is listed with what holds it`() {
            #expect(Self.places("func f(_ a: @unchecked Sendable) {}").map(\.subject) == [""])
            #expect(Self.places("@unchecked struct A {}").map(\.subject) == ["A"])
            #expect(Self.places("@preconcurrency extension Kit.A<Int> {}").map(\.subject) == ["Kit.A"])
            #expect(Self.places("@preconcurrency import struct Kit.A").map(\.subject) == ["import Kit.A"])
            #expect(Self.places("@preconcurrency protocol P {}").map(\.subject) == ["P"])
        }

        @Test
        func `an assumption is told by the member that holds it`() {
            let text = """
                actor A {
                    init() { assumeIsolated {} }
                    deinit { assumeIsolated {} }
                    subscript(_ a: Int) -> Int { assumeIsolated { a } }
                    var value: Int { assumeIsolated { 1 } }
                    let made = { assumeIsolated { 1 } }()
                    var stored = assumeIsolated(1)
                    func f() { let g = { assumeIsolated {} } }
                }
                run { assumeIsolated {} }
                if a { assumeIsolated() }
                """
            #expect(
                Self.places(text).map(\.subject) == [
                    "A init", "A deinit", "A subscript", "A value", "A made", "A stored", "A func f", "top level", "top level",
                ]
            )
        }

        @Test
        func `an assumption in a statement of a script is bound to that statement, and in a variable's closure to the variable`() {
            func digest(_ text: Swift.String) -> Swift.String? { Self.places(text).first?.identity.digest.description }
            #expect(digest("if a {\nassumeIsolated {}\n}\nrun()") == digest("if a {\nassumeIsolated {}\n}\nstop()"))
            #expect(digest("if a {\nassumeIsolated {}\n}") != digest("if b {\nassumeIsolated {}\n}"))
            #expect(Self.places("if a { let g = { assumeIsolated {} } }").map(\.subject) == ["g"])
            #expect(digest("if a {\nlet g = { assumeIsolated {} }\n}") == digest("if b {\nlet g = { assumeIsolated {} }\n}"))
        }

        @Test
        func `each way to write a function type or a Sendable type in a bit cast is seen`() {
            func isListed(_ type: Swift.String) -> Swift.Bool {
                Self.kinds("typealias Handler = () -> Void\nlet a = unsafeBitCast(x, to: \(type))") == [.cast]
            }
            for type in ["(@MainActor () -> Void).self", "(() -> Void)!.self", "(() -> Void).Type.self", "Kit.Handler.self", "Optional<() -> Void>.self", "handler"] {
                #expect(isListed(type) == (type != "handler"), "\(type)")
            }
            for type in ["[Int].self", "(Int, () -> Void).self", "Optional.self", "Swift.Optional<Int>.self", "(@convention(thin) () -> Void).self"] {
                #expect(!isListed(type), "\(type)")
            }
        }

        @Test
        func `a manifest's flags and modes are read in each form, and one that says nothing is passed over`() {
            func kinds(_ line: Swift.String) -> [Source.Swift.Safety.Waiver.Kind] { Self.kinds("// swift-tools-version: 6.4\n\(line)", path: "Package@swift-6.4.swift") }
            #expect(kinds("let a = [.unsafeFlags([\"-swift-version\", \"5\"])]") == [.flag])
            #expect(kinds("let a = [.unsafeFlags([\"-swift-version\", \"6\"])]").isEmpty)
            #expect(kinds("let a = [.unsafeFlags([\"-swift-version\"])]").isEmpty)
            #expect(kinds("let a = Package(name: \"a\", swiftLanguageModes: modes)").isEmpty)
            #expect(kinds("let a = Package(name: \"a\", swiftLanguageVersions: [.version(\"6\"), .v4_2])").isEmpty)
            #expect(kinds("let a = Package(name: \"a\", swiftLanguageVersions: [.v4_2])") == [.mode])
            #expect(Self.kinds("", path: "Package.swift").isEmpty)
            #expect(Self.kinds("import PackageDescription\n", path: "Package.swift").isEmpty)
            #expect(Self.kinds("// swift-tools-version: 5.9\nlet a = [.swiftLanguageMode(.v6)]\n", path: "Package.swift").isEmpty)
        }

        @Test(arguments: ["struct", "class", "enum", "actor", "protocol"])
        func `the text of each kind of type is bound to its opt-out`(kind: Swift.String) {
            func digest(_ body: Swift.String) -> Source.Swift.Safety.Waiver? { Self.places("extension A: @unchecked Sendable {}\n\(kind) A { \(body) }").first }
            #expect(digest("")?.identity.digest != digest("func f() {}")?.identity.digest)
        }

        @Test
        func `a digest ends when the type's text changes, in any of its files`() {
            let holder = "final class A: @unchecked Sendable { var x = 0 }"
            func keys(_ first: Swift.String, _ second: Swift.String) -> [Swift.String] {
                Source.Swift.Safety.Waiver.places(in: [.init(path: "A.swift", text: first), .init(path: "B.swift", text: second)]).map(\.identity.digest.description)
            }
            #expect(keys(holder, "extension A { func f() {} }") == keys("\n\n" + holder, "extension A { func f() {} }"))
            #expect(keys(holder, "extension A { func f() {} }") != keys(holder, "extension A { func f() { x += 1 } }"))
        }
    }
#endif
