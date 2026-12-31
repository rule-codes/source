#if SwiftSyntax
    internal import Cardinal
    import Path
    import Source
    internal import Source_Swift
    @testable import Source_Swift_Rename
    internal import Standard_Library_Extensions
    import Testing
    internal import Text

    enum `Source.Swift.Rename Tests` {}

    extension `Source.Swift.Rename Tests` {
        @Suite struct Test {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
        }

        static func site(_ needle: Swift.String, in text: Swift.String, old: Swift.String, new: Swift.String, skip: Swift.Int = 0) -> Source.Swift.Rename.Site {
            var lineNumber = 0
            var seen = 0
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                lineNumber += 1
                var rest = Swift.Substring(line)
                var offset = 0
                while let range = rest.range(of: needle) {
                    let column = offset + rest.utf8.distance(from: rest.startIndex, to: range.lowerBound) + 1
                    if seen == skip {
                        return .init(
                            path: "a.swift",
                            line: Text.Line.Number(Swift.UInt(lineNumber)),
                            column: Text.Line.Column(_unchecked: Cardinal(Swift.UInt(column))),
                            old: old,
                            new: new
                        )
                    }
                    seen += 1
                    offset = column - 1 + needle.utf8.count
                    rest = rest[range.upperBound...]
                }
            }
            fatalError("\(needle) is not in the text")
        }

        static func rewrite(_ needle: Swift.String, in text: Swift.String, old: Swift.String, new: Swift.String, skip: Swift.Int = 0) -> Source.Swift.Rename.Site {
            let found = site(needle, in: text, old: old, new: new, skip: skip)
            return .init(path: found.path, line: found.line, column: found.column, old: old, new: new, rewrite: true)
        }
    }

    extension `Source.Swift.Rename Tests`.Test.Unit {
        @Test func `a build's output gives one site for each place, without colours`() {
            let output = """
                \u{1B}[1m/w/queue/Sources/Q.swift:3:75: \u{1B}[0m\u{1B}[0;1;35mwarning: \u{1B}[0m\u{1B}[1m'popBack' is deprecated: renamed to 'pop(from:)' [#DeprecatedDeclaration]
                /w/queue/Sources/Q.swift:3:75: warning: 'popBack' is deprecated: renamed to 'pop(from:)' [#DeprecatedDeclaration]
                /w/queue/Sources/Q.swift:3:75: note: use 'pop(from:)' instead
                /w/deque/Sources/D.swift:9:4: error: 'Cyclic' has been renamed to 'Ring.Static'
                /w/deque/Sources/D.swift:9:4: warning: 'Other' is deprecated: use something else
                """
            #expect(
                Source.Swift.Rename.Site.all(in: output, marker: "rewrite: ") == [
                    .init(path: "/w/queue/Sources/Q.swift", line: 3, column: 75, old: "popBack", new: "pop(from:)"),
                    .init(path: "/w/deque/Sources/D.swift", line: 9, column: 4, old: "Cyclic", new: "Ring.Static"),
                ]
            )
        }

        @Test func `a deprecated use reported as an error, or as replaced by a path, is a site`() {
            let output = """
                /w/queue/Sources/Q.swift:18:15: error: 'pushBack' is deprecated: replaced by 'push.back(_:)' [#DeprecatedDeclaration]
                /w/queue/Sources/Q.swift:26:15: error: 'withUnique(consuming:_:)' is deprecated: renamed to 'modify(consuming:_:)' [#DeprecatedDeclaration]
                /w/queue/Sources/Q.swift:30:9: error: 'removeFront()' is deprecated: rewrite: remove(from: .front) [#DeprecatedDeclaration]
                """
            #expect(
                Source.Swift.Rename.Site.all(in: output, marker: "rewrite: ") == [
                    .init(path: "/w/queue/Sources/Q.swift", line: 18, column: 15, old: "pushBack", new: "push.back(_:)"),
                    .init(path: "/w/queue/Sources/Q.swift", line: 26, column: 15, old: "withUnique(consuming:_:)", new: "modify(consuming:_:)"),
                    .init(path: "/w/queue/Sources/Q.swift", line: 30, column: 9, old: "removeFront()", new: "remove(from: .front)", rewrite: true),
                ]
            )
            let text = "store.pushBack(element)\n"
            let outcome = Source.Swift.Rename.apply(
                [`Source.Swift.Rename Tests`.site("pushBack", in: text, old: "pushBack", new: "push.back(_:)")],
                to: text
            )
            #expect(outcome.text == "store.push.back(element)\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a rewrite of a type moves its generic arguments`() {
            let text = "extension Q where S.Element == Node<Element, 1> { let node = Lower.Node<E, 2>(value) }\n"
            let sites = [0, 1].map { skip in
                let found = `Source.Swift.Rename Tests`.site("Node", in: text, old: "Node", new: "Buffer<$0>.Node<$1>", skip: skip)
                return Source.Swift.Rename.Site(path: found.path, line: found.line, column: found.column, old: found.old, new: found.new, rewrite: true)
            }
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(outcome.text == "extension Q where S.Element == Buffer<Element>.Node<1> { let node = Buffer<E>.Node<2>(value) }\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a rewrite at an initializer written as the type's name takes its arguments`() {
            let text = "let point = Tagged<Grid, Int>(raw) + Tagged(other)\n"
            let sites = [0, 1].map { skip in
                let found = `Source.Swift.Rename Tests`.site("Tagged", in: text, old: "init(_:)", new: "Tagged.quantized($0)", skip: skip)
                return Source.Swift.Rename.Site(path: found.path, line: found.line, column: found.column, old: found.old, new: found.new, rewrite: true)
            }
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(outcome.text == "let point = Tagged<Grid, Int>.quantized(raw) + Tagged.quantized(other)\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a name written with its module is renamed over the module too`() {
            let text = "func point<Parameter: Magnitude::Scalar>(at: Parameter) {}\n"
            let site = `Source.Swift.Rename Tests`.site("Magnitude", in: text, old: "Scalar", new: "Magnitude.Scalar")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == "func point<Parameter: Magnitude::Magnitude.Scalar>(at: Parameter) {}\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a method is renamed and its call relabelled`() {
            let text = "let x = ring.popBack(3) + ring.firstVacant()\n"
            let sites = [
                `Source.Swift.Rename Tests`.site("popBack", in: text, old: "popBack(_:)", new: "pop(from:)"),
                `Source.Swift.Rename Tests`.site("firstVacant", in: text, old: "firstVacant()", new: "vacancy()"),
            ]
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(outcome.text == "let x = ring.pop(from: 3) + ring.vacancy()\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a label is dropped where the new name has an underscore`() {
            let text = "buffer.append(assumingUnique: element)\n"
            let site = `Source.Swift.Rename Tests`.site("append", in: text, old: "append(assumingUnique:)", new: "add(_:)")
            #expect(Source.Swift.Rename.apply([site], to: text).text == "buffer.add(element)\n")
        }

        @Test func `a reference written with its labels takes the new ones`() {
            let text = "let f = ring.popBack(_:)\n"
            let site = `Source.Swift.Rename Tests`.site("popBack", in: text, old: "popBack(_:)", new: "pop(from:)")
            #expect(Source.Swift.Rename.apply([site], to: text).text == "let f = ring.pop(from:)\n")
        }

        @Test func `a type is renamed to a nested path`() {
            let text = "let field: Type.Record.Field = .init()\nlet other: Record.Field = .init()\n"
            let site = `Source.Swift.Rename Tests`.site("Field", in: text, old: "Field", new: "Algebra.Shape.Field")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == "let field: Algebra.Shape.Field = .init()\nlet other: Record.Field = .init()\n")
        }

        @Test func `a trailing closure counts as an argument`() {
            let text = "shared.withUnique { $0.append(1) }\n"
            let site = `Source.Swift.Rename Tests`.site("withUnique", in: text, old: "withUnique(_:)", new: "modify(_:)")
            #expect(Source.Swift.Rename.apply([site], to: text).text == "shared.modify { $0.append(1) }\n")
        }

        @Test func `an initializer is relabelled at the type's name`() {
            let text = "let p = Properties(fields, requiresMemberwise: true)\n"
            let site = `Source.Swift.Rename Tests`.site("Properties", in: text, old: "init(_:requiresMemberwise:)", new: "init(_:memberwise:)")
            #expect(Source.Swift.Rename.apply([site], to: text).text == "let p = Properties(fields, memberwise: true)\n")
        }

        @Test func `a rewrite replaces the use and keeps its arguments`() {
            let output = """
                /w/q/Q.swift:1:8: warning: 'removeFront()' is deprecated: rewrite: remove(from: .front) [#DeprecatedDeclaration]
                /w/q/Q.swift:2:8: warning: 'insertBack' is deprecated: rewrite: insert($0, at: .back)
                /w/q/Q.swift:3:8: warning: 'peekFront' is deprecated: rewrite: peek(at: .front, $0)
                /w/q/Q.swift:4:8: warning: 'occupiedSlots' is deprecated: rewrite: occupied
                """
            let text = "linked.removeFront()\nlinked.insertBack(make(1, 2))\nlinked.peekFront { $0.value }\nbuffer.occupiedSlots\n"
            let sites = Source.Swift.Rename.Site.all(in: output, marker: "rewrite: ")
            #expect(sites.count == 4)
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(outcome.refused.isEmpty)
            #expect(
                outcome.text
                    == "linked.remove(from: .front)\nlinked.insert(make(1, 2), at: .back)\nlinked.peek(at: .front, { $0.value })\nbuffer.occupied\n"
            )
        }

        @Test func `a module is renamed where it is imported, selected or qualifies a name`() {
            let modules = ["Buffer_Shared": "Buffer_Sharing", "Type_Algebra": "Algebra_Shape"]
            let source = """
                public import Buffer_Shared
                import Buffer_Sharing
                import Type_Algebra
                let a: Buffer_Shared::Buffer.Shared<Int>
                let b = Buffer_Shared.Buffer.Shared<Int>.self
                let c = x.Type_Algebra
                """
            #expect(
                Source.Swift.Rename.apply(modules: modules, to: source) == """
                    public import Buffer_Sharing
                    import Algebra_Shape
                    let a: Buffer_Sharing::Buffer.Shared<Int>
                    let b = Buffer_Sharing.Buffer.Shared<Int>.self
                    let c = x.Type_Algebra
                    """
            )
        }
    }

    extension `Source.Swift.Rename Tests`.Test.`Edge Case` {
        @Test func `a call that leaves defaulted arguments out keeps them out under the new labels`() {
            let text = "buffer.removeAll()\nlet arc = quarterCircle(center: c, radius: r)\n"
            let sites = [
                `Source.Swift.Rename Tests`.site("removeAll", in: text, old: "removeAll(keepingCapacity:)", new: "clear(keeping:)"),
                `Source.Swift.Rename Tests`.site(
                    "quarterCircle",
                    in: text,
                    old: "quarterCircle(center:radius:clockwise:)",
                    new: "arc(at:radius:clockwise:)"
                ),
            ]
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(outcome.text == "buffer.clear()\nlet arc = arc(at: c, radius: r)\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a rewrite of a call that leaves defaulted arguments out drops them from the text`() {
            let text = "let image = Image(width: w, height: h)\n"
            let site = `Source.Swift.Rename Tests`.rewrite(
                "Image",
                in: text,
                old: "init(width:height:palette:)",
                new: "Image.init(width: Cardinal($0), height: Cardinal($1), palette: $2)"
            )
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == "let image = Image.init(width: Cardinal(w), height: Cardinal(h))\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a rewrite that needs a left-out argument inside an expression is refused`() {
            let text = "let image = Image(width: w)\n"
            let site = `Source.Swift.Rename Tests`.rewrite(
                "Image",
                in: text,
                old: "init(width:depth:)",
                new: "Image.init(width: Cardinal($0), depth: Cardinal($1))"
            )
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a new name that moves a label is refused, not applied by place`() {
            let text = "let m = Message(options: [], rcode: .noError)\n"
            let site = `Source.Swift.Rename Tests`.site("Message", in: text, old: "init(options:rcode:)", new: "init(rcode:options:)")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.map(\.reason) == ["the new name moves the label `rcode:` to another place"])
        }

        @Test func `a closure's own $0 stays when a rewrite is applied`() {
            let text = "let h = Hash(blockLength: b, outputLength: l) { $0 }\n"
            let site = `Source.Swift.Rename Tests`.rewrite(
                "Hash",
                in: text,
                old: "init(blockLength:outputLength:_:)",
                new: "Hash.init(blockLength: Cardinal(UInt($0)), outputLength: Cardinal(UInt($1)), $2)"
            )
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == "let h = Hash.init(blockLength: Cardinal(UInt(b)), outputLength: Cardinal(UInt(l)), { $0 })\n")
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a property rewrite keeps the member that follows it`() {
            let text = "let n = 2.weeksOfYear.subtracting(3.days, in: c)\nlet m = Terminal.Mode.Screen.enable.dropLast()\n"
            let sites = [
                `Source.Swift.Rename Tests`.rewrite("weeksOfYear", in: text, old: "weeksOfYear", new: "component(.weekOfYear)"),
                `Source.Swift.Rename Tests`.rewrite("enable", in: text, old: "enable", new: "ECMA.`48`.Screen.alternateBufferEnter"),
            ]
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(
                outcome.text
                    == "let n = 2.component(.weekOfYear).subtracting(3.days, in: c)\nlet m = ECMA.`48`.Screen.alternateBufferEnter.dropLast()\n"
            )
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a type rewrite to a backticked path keeps the call and the member after it`() {
            let text = "let a = Punycode.decode(\"a-\")\nlet b = Name(raw)\nlinked.removeFront()\n"
            let sites = [
                `Source.Swift.Rename Tests`.rewrite("Punycode", in: text, old: "Punycode", new: "IETF.RFC.`3492`"),
                `Source.Swift.Rename Tests`.rewrite("Name", in: text, old: "Name", new: "IETF.RFC.`1035`.Domain"),
                `Source.Swift.Rename Tests`.rewrite("removeFront", in: text, old: "removeFront", new: "remove(from: .front)"),
            ]
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(
                outcome.text
                    == "let a = IETF.RFC.`3492`.decode(\"a-\")\nlet b = IETF.RFC.`1035`.Domain(raw)\nlinked.remove(from: .front)\n"
            )
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a use of a deprecated callAsFunction, placed at its parenthesis, is renamed`() {
            let text = "let a = x.serialize(pretty: true)\nlet b = y.serialize(pretty: false)\nlet c = z.drop(n)\n"
            let sites = [
                `Source.Swift.Rename Tests`.rewrite(
                    "(",
                    in: text,
                    old: "callAsFunction(pretty:)",
                    new: "callAsFunction($0 ? .indented : .compact)"
                ),
                `Source.Swift.Rename Tests`.rewrite("(", in: text, old: "callAsFunction(pretty:)", new: "bytes($0)", skip: 1),
                `Source.Swift.Rename Tests`.site("(", in: text, old: "callAsFunction(_:)", new: "apply(count:)", skip: 2),
            ]
            let outcome = Source.Swift.Rename.apply(sites, to: text)
            #expect(
                outcome.text
                    == "let a = x.serialize(true ? .indented : .compact)\nlet b = y.serialize.bytes(false)\nlet c = z.drop.apply(count: n)\n"
            )
            #expect(outcome.refused.isEmpty)
        }

        @Test func `a place that holds another token is refused`() {
            let text = "let x = ring.pop(from: 3)\n"
            let site = `Source.Swift.Rename Tests`.site("pop", in: text, old: "popBack(_:)", new: "pop(from:)")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.map(\.reason) == ["the token there is `pop`, not `popBack`"])
        }

        @Test func `a rewrite that names an argument the call does not write is refused`() {
            let output = "/w/q/Q.swift:1:8: warning: 'insertBack' is deprecated: rewrite: insert($0, at: $1)\n"
            let text = "linked.insertBack(1)\n"
            let outcome = Source.Swift.Rename.apply(Source.Swift.Rename.Site.all(in: output, marker: "rewrite: "), to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a renamed type keeps its generic arguments`() {
            let text = "func a() -> some SQL.QueryExpression<Int> {}\n"
            let site = `Source.Swift.Rename Tests`.site("QueryExpression", in: text, old: "QueryExpression", new: "SQL.Query.Expression")
            #expect(Source.Swift.Rename.apply([site], to: text).text == "func a() -> some SQL.Query.Expression<Int> {}\n")
        }

        @Test func `a path that would drop a qualifier's generic arguments is refused`() {
            let text = "let a: Outer<Int>.Entry\n"
            let site = `Source.Swift.Rename Tests`.site("Entry", in: text, old: "Entry", new: "Table.Entry")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a module selector is never lost`() {
            let text = "let a: Package::Target.Name\n"
            let atModule = `Source.Swift.Rename Tests`.site("Package", in: text, old: "Target", new: "Package.Target")
            #expect(Source.Swift.Rename.apply([atModule], to: text).text == "let a: Package::Package.Target.Name\n")
            let atName = `Source.Swift.Rename Tests`.site("Name", in: text, old: "Name", new: "Census.Name")
            let outcome = Source.Swift.Rename.apply([atName], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a type path is not written as a module`() {
            let text = "let a: ModelContextProtocol::MCP.Tool\n"
            let site = `Source.Swift.Rename Tests`.site(
                "ModelContextProtocol",
                in: text,
                old: "ModelContextProtocol",
                new: "LinuxFoundation.ModelContextProtocol"
            )
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a type hoisted to the top level loses its qualifier`() {
            let text = "let a: Hash.Entry<Int>\nlet b = Hash.Entry.self\n"
            let sites = [0, 1].map { `Source.Swift.Rename Tests`.site("Entry", in: text, old: "Entry", new: "__DictionaryEntry", skip: $0) }
            #expect(Source.Swift.Rename.apply(sites, to: text).text == "let a: __DictionaryEntry<Int>\nlet b = __DictionaryEntry.self\n")
        }

        @Test func `an initializer rewritten on its argument is refused`() {
            let text = "let a: Bounded = .init(x)\n"
            let site = `Source.Swift.Rename Tests`.rewrite("init", in: text, old: "init(_:)", new: "$0.bounded()")
            let outcome = Source.Swift.Rename.apply([site], to: text)
            #expect(outcome.text == text)
            #expect(outcome.refused.count == 1)
        }

        @Test func `a place on a line past the largest number is refused`() {
            let output = "/w/q/Q.swift:9223372036854775808:1: warning: 'a' is deprecated: renamed to 'b'\n"
            let sites = Source.Swift.Rename.Site.all(in: output, marker: "rewrite: ")
            #expect(sites.count == 1)
            let outcome = Source.Swift.Rename.apply(sites, to: "a\n")
            #expect(outcome.text == "a\n")
            #expect(outcome.refused.map(\.reason) == ["no token begins at 9223372036854775808:1"])
        }

        @Test func `an import the map does not name stays, also when its module is imported twice`() {
            let modules = ["B": "C"]
            #expect(Source.Swift.Rename.apply(modules: modules, to: "import A\nimport B\npublic import A\n") == "import A\nimport C\npublic import A\n")
            #expect(Source.Swift.Rename.apply(modules: modules, to: "import B\npublic import C\n") == "public import C\n")
        }

        @Test func `a text with nothing to rename stays as it is`() {
            let modules = ["Old_Module": "New_Module"]
            let source = "import Foundation\nimport Foundation\nlet a = [1, 1]\n"
            #expect(Source.Swift.Rename.apply(modules: modules, to: source) == source)
        }
    }

    extension `Source.Swift.Rename Tests`.Test.Unit {
        @Test func `a forwarder no build warns at is deleted, and one a build warns at is kept`() {
            let text = """
                public struct Ring {
                    public func pop(from: Int) -> Int { from }

                    /// The old name.
                    @available(*, deprecated, renamed: "pop(from:)")
                    public func popBack(_ x: Int) -> Int { pop(from: x) }

                    @available(*, deprecated, message: "rewrite: pop(from: 0)")
                    public var front: Int { pop(from: 0) }

                    @available(*, deprecated, message: "use the typed form")
                    public func old() {}
                }

                extension Ring {
                    @available(*, deprecated, renamed: "Ring")
                    public typealias Cyclic = Ring
                }

                """
            let output = "/w/a.swift:8:32: warning: 'popBack' is deprecated: renamed to 'pop(from:)' [#DeprecatedDeclaration]\n"
            let used = Swift.Set(Source.Swift.Rename.Site.all(in: output, marker: "rewrite: ").map(Source.Swift.Rename.Forwarder.Key.init))
            let retirement = Source.Swift.Rename.retire(text, keeping: used, marker: "rewrite: ")
            #expect(retirement.deleted.map(\.name) == ["front", "Cyclic"])
            #expect(retirement.kept.map(\.name) == ["popBack"])
            #expect(!retirement.empty)
            #expect(
                retirement.text == """
                    public struct Ring {
                        public func pop(from: Int) -> Int { from }

                        /// The old name.
                        @available(*, deprecated, renamed: "pop(from:)")
                        public func popBack(_ x: Int) -> Int { pop(from: x) }

                        @available(*, deprecated, message: "use the typed form")
                        public func old() {}
                    }

                    """
            )
        }

        @Test func `a file left with only imports is empty`() {
            let text = "import Ring\n\n@available(*, deprecated, renamed: \"Ring\")\npublic typealias Cyclic = Ring\n"
            let retirement = Source.Swift.Rename.retire(text, keeping: [], marker: "rewrite: ")
            #expect(retirement.deleted.map(\.name) == ["Cyclic"])
            #expect(retirement.empty)
        }

        @Test func `an extension that states a conformance stays when its forwarders go`() {
            let text = "extension Ring: Sendable {\n    @available(*, deprecated, renamed: \"pop(from:)\")\n    func popBack() {}\n}\n"
            let retirement = Source.Swift.Rename.retire(text, keeping: [], marker: "rewrite: ")
            #expect(retirement.text == "extension Ring: Sendable {\n}\n")
        }
    }

    extension `Source.Swift.Rename Tests`.Test.`Edge Case` {
        struct Use: Sendable {
            let text: Swift.String
            let at: Swift.String
            let old: Swift.String
            let new: Swift.String
            var rewrite = false
            let result: Swift.String

            var site: Source.Swift.Rename.Site {
                rewrite ? `Source.Swift.Rename Tests`.rewrite(at, in: text, old: old, new: new) : `Source.Swift.Rename Tests`.site(at, in: text, old: old, new: new)
            }
        }

        @Test(arguments: [
            Use(text: "ring.pop()", at: "pop", old: "popBack()", new: "pop(from: .back)", rewrite: true, result: "the token there is `pop`, not `popBack`"),
            Use(text: "let a: Package::Target = x", at: "Package", old: "Other", new: "New", result: "the token there is `Package`, not `Other`"),
            Use(text: "a", at: "a", old: "", new: "b", result: "the token there is `a`, not ``"),
            Use(text: "let a = (1, 2)", at: "(", old: "callAsFunction(_:)", new: "apply(_:)", result: "the `(` at 1:9 opens no call"),
            Use(text: "z(n)", at: "(", old: "callAsFunction(_:)", new: "apply($0, $1)", rewrite: true, result: "the rewrite names $1 and the call writes 1 arguments"),
            Use(text: "z(n)", at: "(", old: "callAsFunction(_:)", new: "take.apply(_:)", result: "a call of the value cannot be renamed to the path take.apply"),
            Use(text: "z(1, 2)", at: "(", old: "callAsFunction(_:)", new: "callAsFunction(count:)", result: "the call writes 2 arguments and the new name has 1 labels"),
            Use(text: "let a: Node<Int>", at: "Node", old: "Node", new: "Buffer<$0>.Node<$1>", rewrite: true, result: "the rewrite names $1 and the type writes 1 generic arguments"),
            Use(text: "let f = ring.popBack", at: "popBack", old: "popBack(_:)", new: "pop($0)", rewrite: true, result: "the rewrite takes arguments and no call is written there"),
            Use(text: "make(1) { 2 }", at: "make", old: "make(_:b:_:)", new: "build($0, $1, $2)", rewrite: true, result: "the call leaves out defaulted arguments and has a trailing closure"),
            Use(text: "make(z: 1)", at: "make", old: "make(a:b:)", new: "build($0, $1)", rewrite: true, result: "the call's labels do not match make(a:b:)"),
            Use(text: "let f = Ring.init", at: "init", old: "init(_:)", new: "Ring.make($0)", rewrite: true, result: "the rewrite is of an initializer and no call is written there"),
            Use(text: "let a = z(1)", at: "(", old: "init(_:)", new: "Z.make($0)", rewrite: true, result: "the rewrite is of an initializer and no call is written there"),
            Use(text: "let a: Ring.Node = x", at: "Ring", old: "init(_:)", new: "Ring.make($0)", rewrite: true, result: "the rewrite is of an initializer and no call is written there"),
            Use(text: "let a: Ring.Node = x", at: "Node", old: "init(_:)", new: "Node.make($0)", rewrite: true, result: "the rewrite is of an initializer and no call is written there"),
            Use(text: "let f = ring.popBack", at: "popBack", old: "popBack(_:)", new: "pop(from:)", result: "the new name has labels and no call is written there"),
            Use(text: "ring.popBack(1, 2)", at: "popBack", old: "popBack(_:)", new: "pop(from:)", result: "the call writes 2 arguments and the new name has 1 labels"),
            Use(text: "let a: Package::Name", at: "Name", old: "Name", new: "Census.Name", result: "the module selector there cannot be kept before Census.Name"),
        ])
        func `a use that cannot be renamed keeps its text, and the refusal says why`(use: Use) {
            let outcome = Source.Swift.Rename.apply([use.site], to: use.text)
            #expect(outcome.text == use.text)
            #expect(outcome.applied.isEmpty)
            #expect(outcome.refused == [.init(site: use.site, reason: use.result)])
        }

        @Test(arguments: [
            Use(text: "z(n)", at: "(", old: "callAsFunction(_:)", new: "apply(_:)", result: "z.apply(n)"),
            Use(text: "let a = Kit::make(1)", at: "Kit", old: "make(_:)", new: "build(_:)", result: "let a = Kit::build(1)"),
            Use(text: "a.run { 1 } done: { 2 }", at: "run", old: "run(_:done:)", new: "start($0, then: $1)", rewrite: true, result: "a.start({ 1 }, then: { 2 })"),
            Use(text: "a.run { 1 } done: { 2 }", at: "run", old: "run(_:done:)", new: "start(_:done:)", result: "a.start { 1 } done: { 2 }"),
            Use(text: "make(a: 1)", at: "make", old: "make(a:b:)", new: "f($0, $1) + g(2)", rewrite: true, result: "f(1) + g(2)"),
            Use(text: "make(b: 1)", at: "make", old: "make(a:b:)", new: "f(  $0, $1)", rewrite: true, result: "f(  1)"),
            Use(text: "make(b: 1)", at: "make", old: "make(a:b:)", new: "build(from:to:)", result: "build(to: 1)"),
            Use(text: "make(1)", at: "make", old: "make(_:b:)", new: "build(at:b:)", result: "build(at: 1)"),
            Use(text: "log(1)", at: "log", old: "log(_:)", new: "write($tag, $0)", rewrite: true, result: "write($tag, 1)"),
            Use(text: "let a = Ring.init(1)", at: "init", old: "init(_:)", new: "Ring.make($0)", rewrite: true, result: "let a = Ring.make(1)"),
            Use(text: "let a: Lower.Node<Int, 2>", at: "Node", old: "Node", new: "Buffer<$0>.Node<$1>", rewrite: true, result: "let a: Buffer<Int>.Node<2>"),
            Use(text: "func old() {}", at: "old", old: "old", new: "fresh", rewrite: true, result: "func fresh() {}"),
            Use(text: "let a: Entry", at: "Entry", old: "Entry", new: "__DictionaryEntry", result: "let a: __DictionaryEntry"),
            Use(text: "let a: Field", at: "Field", old: "Field", new: "Algebra.Shape.Field", result: "let a: Algebra.Shape.Field"),
            Use(text: "let a: Package::Name", at: "Name", old: "Name", new: "Name.Entry", result: "let a: Package::Name.Entry"),
            Use(text: "let a = mode.enable", at: "enable", old: "enable", new: "ECMA.enter", rewrite: true, result: "let a = mode.ECMA.enter"),
            Use(text: "let a = Mode.enable", at: "enable", old: "enable", new: "`48`.enter", rewrite: true, result: "let a = `48`.enter"),
            Use(text: "let a = b.mode.enable", at: "enable", old: "enable", new: "ECMA.enter", rewrite: true, result: "let a = b.mode.ECMA.enter"),
            Use(text: "let a: Mode = .Screen.enable", at: "enable", old: "enable", new: "ECMA.enter", rewrite: true, result: "let a: Mode = .Screen.ECMA.enter"),
        ])
        func `a use is written under its new name`(use: Use) {
            let outcome = Source.Swift.Rename.apply([use.site], to: use.text)
            #expect(outcome.text == use.result)
            #expect(outcome.applied == [use.site])
            #expect(outcome.refused.isEmpty)
        }

        @Test(arguments: [
            "a.swift:1:1: warning: 'a' is deprecated: renamed to 'b",
            "a.swift:1:1: warning: 'a' is deprecated: renamed to ''",
            "a.swift: warning: 'a' is deprecated: renamed to 'b'",
            "a.swift:x:1: warning: 'a' is deprecated: renamed to 'b'",
            "a.swift:1:x: warning: 'a' is deprecated: renamed to 'b'",
            ":1:1: warning: 'a' is deprecated: renamed to 'b'",
            "a.swift: warning: 'a' is deprecated: rewrite: b",
            "a.swift:1:1: warning: 'a' is deprecated: rewrite: ",
        ])
        func `a build line without a place or a new name is no site`(line: Swift.String) {
            #expect(Source.Swift.Rename.Site.all(in: line, marker: "rewrite: ") == [])
        }

        @Test func `a line in colours is read as the same line without them`() {
            let line = "\u{1B}[1ma.swift:3:75: \u{1B}[0m\u{1B}[0;1;35mwarning: \u{1B}[0m\u{1B}[1m'a' is deprecated: renamed to 'b' [#DeprecatedDeclaration]\u{1B}[0m"
            #expect(Source.Swift.Rename.Site.all(in: line, marker: "rewrite: ") == [.init(path: "a.swift", line: 3, column: 75, old: "a", new: "b")])
        }

        @Test(arguments: [
            ("a=>b=>c", "a", "b=>c"), ("=>b", "", "b"), ("a=>", "a", ""), ("=>", "", ""),
        ])
        func `a text is halved at the first separator, also at either end`(text: Swift.String, before: Swift.String, after: Swift.String) {
            let halves = Source.Swift.Rename.Halves(text[...], around: "=>")
            #expect(halves?.before == before[...])
            #expect(halves?.after == after[...])
            #expect(Source.Swift.Rename.Halves("a = b", around: "=>")?.before == nil)
        }

        @Test func `of three imports of one module the one with its access stated stays`() {
            let modules = ["B": "C"]
            #expect(Source.Swift.Rename.apply(modules: modules, to: "import C\npublic import C\npublic import B\n") == "public import C\n")
        }

        @Test func `every kind of declaration is retired by its own name`() {
            let text = """
                @available(*, deprecated, renamed: "Loop")
                public struct `Ring` {}
                extension Loop {
                    @available(*, deprecated, renamed: "init(of:)")
                    public init(_ size: Int) {}
                    @available(*, deprecated, renamed: "subscript(at:)")
                    public subscript(_ place: Int) -> Int { place }
                    public var size: Int { 0 }
                }
                enum End {
                    @available(*, deprecated, renamed: "front")
                    case `first`
                    case front
                }

                """
            let retirement = Source.Swift.Rename.retire(text, keeping: [], marker: "rewrite: ")
            #expect(retirement.deleted.map(\.name) == ["Ring", "init", "subscript", "first"])
            #expect(retirement.text == "\nextension Loop {\n    public var size: Int { 0 }\n}\nenum End {\n    case front\n}\n")
        }

        @Test func `a declaration whose attribute names no new name for every platform is no forwarder`() {
            let text = """
                @inlinable func a() {}
                @available(macOS 26, *) func b() {}
                @available(*, unavailable, renamed: "a") func e() {}
                @available(macOS, introduced: 10.0, deprecated: 11.0, renamed: "d") func c() {}

                """
            let retirement = Source.Swift.Rename.retire(text, keeping: [], marker: "rewrite: ")
            #expect(retirement.text == text)
            #expect(retirement.deleted.isEmpty && retirement.kept.isEmpty && !retirement.empty)
        }

        @Test func `an extension that was empty before stays`() {
            let text = "extension Ring {}\n@available(*, deprecated, renamed: \"\")\ntypealias Cyclic = Ring\n"
            let retirement = Source.Swift.Rename.retire(text, keeping: [], marker: "rewrite: ")
            #expect(retirement.text == "extension Ring {}\n")
            #expect(retirement.deleted.map(\.target) == [""])
        }

        @Test func `a file whose forwarders are all in use stays as it is`() {
            let text = "@available(*, deprecated, renamed: \"Ring\")\npublic typealias Cyclic = Ring\n"
            let site = `Source.Swift.Rename Tests`.site("Cyclic", in: text, old: "Cyclic", new: "Ring")
            let retirement = Source.Swift.Rename.retire(text, keeping: [.init(site)], marker: "rewrite: ")
            #expect(retirement.text == text)
            #expect(retirement.kept.map(\.name) == ["Cyclic"])
            #expect(retirement.deleted.isEmpty)
        }
    }
#endif
