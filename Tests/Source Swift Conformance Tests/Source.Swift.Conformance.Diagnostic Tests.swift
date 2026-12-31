#if SwiftSyntax
    internal import Path
    import Source
    internal import Source_Swift
    import Source_Swift_Conformance
    import Testing

    @Suite struct `Source.Swift.Conformance.Diagnostic Tests` {
        static func message(_ text: Swift.String) -> Source.Swift.Conformance.Diagnostic { .init(file: "A.swift", line: 1, error: true, message: text) }

        @Test func `a line without a file, a line number and a column is no diagnostic`() {
            for line in ["error: no such module", ": error: x", "3:9: error: x", "A.swift: error: x", "A.swift:3: error: x", "A.swift:b:9: error: x", "A.swift:3:b: error: x", "A.swift:3:9: note: x"] {
                #expect(Source.Swift.Conformance.Diagnostic.all(in: line).isEmpty, "\(line)")
            }
        }

        @Test func `a diagnostic is read once, with spaces before it and a colon in its path`() {
            let output = "  C:/A.swift:3:9: warning: x\nC:/A.swift:3:9: warning: x\nC:/A.swift:3:9: error: x: error: y"
            #expect(
                Source.Swift.Conformance.Diagnostic.all(in: output) == [
                    .init(file: "C:/A.swift", line: 3, error: false, message: "x"), .init(file: "C:/A.swift", line: 3, error: true, message: "x: error: y"),
                ]
            )
        }

        @Test(arguments: Source.Swift.Conformance.Name.allCases)
        func `each way the compiler refuses a conformance names that conformance`(name: Source.Swift.Conformance.Name) {
            for text in ["type 'A' does not conform to the '\(name.spelled)' protocol", "requires that 'A' conform to '\(name.spelled)'", "type 'A' does not conform to protocol '\(name.spelled)'"] {
                #expect(Self.message(text).refuses(name), "\(text)")
                #expect(Source.Swift.Conformance.Name.allCases.count { Self.message(text).refuses($0) } == 1, "\(text)")
            }
            #expect(!Self.message("cannot find '\(name.spelled)' in scope").refuses(name))
        }

        @Test func `a given argument misses a requirement in any of the compiler's four ways, also through a member or the module`() {
            for text in ["does not conform to protocol 'P'", "be equivalent", "requires that x", "is not a member type of y"] {
                for name in ["'Int'", "'Int.Element'", "'Swift.Never'", "'Swift.String.Index'", "'Own'"] {
                    #expect(Source.Swift.Conformance.Diagnostic.unmet("\(name) \(text)", given: ["Own"]), "\(name) \(text)")
                }
                #expect(!Source.Swift.Conformance.Diagnostic.unmet("'Own' \(text)"), "\(text)")
            }
            #expect(!Source.Swift.Conformance.Diagnostic.unmet("cannot find 'Int' in scope"))
        }

        @Test func `a qualified name in a diagnostic names the longest key it ends with`() {
            let needs = Self.message("stored property 'request' of 'Sendable'-conforming struct 'Input' has non-Sendable type 'Xcode.Archive.Request?'")
            #expect(needs.qualified(among: ["Request", "Archive.Request", "Input"]) == ["Archive.Request"])
            #expect(Self.message("type 'Kit::Plain' is not Sendable.").qualified(among: ["Plain"]) == ["Plain"])
            #expect(Self.message("type 'Array<Kit.Archive.Request>' is not Sendable").qualified(among: ["Archive.Request"]) == ["Archive.Request"])
            #expect(Self.message("type 'Kit.Archive.Thing' is not Sendable").qualified(among: ["Archive", "Kit.Archive"]).isEmpty)
            #expect(Self.message("a Request is not Sendable").qualified(among: ["Request"]).isEmpty)
        }

        @Test(arguments: [
            ("type 'Kit<Value>.Source<Failure>.Status' does not conform to the 'Sendable' protocol", "Kit.Source.Status"),
            ("stored property 'reader' of 'Sendable'-conforming struct 'Recorder' has non-Sendable type 'Kit<Value>.Reader'", "Kit.Reader"),
            ("type 'Kit<(Int) -> Kit.Box<Int>>.Reader' does not conform to the 'Sendable' protocol", "Kit.Reader"),
        ])
        func `a name qualified through a generic type names its key`(text: Swift.String, key: Swift.String) {
            #expect(Self.message(text).qualified(among: ["Kit.Source.Status", "Kit.Reader"]) == [key])
        }

        @Test func `a generic type is named by its own name and by each name among its arguments`() {
            let needs = Self.message("stored property 'content' of 'Sendable'-conforming class 'Live' has non-Sendable type 'Kit<Kit<Value>.Source<Failure>.Content>'")
            #expect(needs.qualified(among: ["Kit", "Kit.Source.Content", "Live"]) == ["Kit", "Kit.Source.Content"])
            #expect(Self.message("type 'Box<Kit.A").qualified(among: ["Box", "Kit.A"]) == ["Box", "Kit.A"])
        }

        @Test func `the subject of a failed Sendable is the name in quotes after it`() {
            #expect(Self.message("of 'Sendable'-conforming generic struct 'A.B' has").sendableSubject == "A.B")
            #expect(Self.message("of 'Sendable'-conforming struct").sendableSubject == nil)
            #expect(Self.message("of 'Sendable'-conforming struct 'A").sendableSubject == nil)
            #expect(Self.message("of a struct 'A'").sendableSubject == nil)
        }
    }
#endif
