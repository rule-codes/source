#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public struct Probe: Sendable, Hashable {
            public let text: Swift.String
            public let lines: [Swift.Int: Question]

            public init(imports: [Swift.String], outside: Swift.Set<Swift.String> = [], questions: [Question]) {
                var text: [Swift.String] = imports.sorted().map { "import \($0)" }
                for module in outside.subtracting(imports).sorted() { text += ["#if canImport(\(module))", "import \(module)", "#endif"] }
                text += [
                    "",
                    "func ask<T: Swift.Sendable & ~Swift.Copyable & ~Swift.Escapable>(sendable: T.Type) {}",
                    "func ask<T: Swift.Equatable & ~Swift.Copyable & ~Swift.Escapable>(equatable: T.Type) {}",
                    "func ask<T: Swift.Hashable & ~Swift.Copyable & ~Swift.Escapable>(hashable: T.Type) {}",
                    "",
                    "final class \(Self.object): Swift.Sendable, Swift.Hashable {",
                    "    static func == (lhs: \(Self.object), rhs: \(Self.object)) -> Swift.Bool { lhs === rhs }",
                    "    func hash(into hasher: inout Swift.Hasher) {}",
                    "}",
                    "",
                    "func probe() {",
                ]
                var lines: [Swift.Int: Question] = [:]
                for (index, question) in questions.enumerated() {
                    var type = question.type
                    var call: [Swift.String] = []
                    if Self.isMetatypeNamed(type) {
                        call.append("    typealias \(Self.alias)\(index) = \(type)")
                        type = "\(Self.alias)\(index)"
                    }
                    call.append("    ask(\(question.conformance.label): \(type).self)")
                    if let generics = question.generics { call = Self.generic(call, in: generics, named: "\(Self.function)\(index)") }
                    func ask() {
                        for line in call {
                            text.append(line)
                            lines[text.count] = question
                        }
                    }
                    if let condition = question.subject.condition {
                        text.append("    #if \(condition)")
                        ask()
                        text.append("    #else")
                        text.append("    #warning(\"\(Self.absent)\")")
                        lines[text.count] = question
                        text.append("    #endif")
                    } else {
                        ask()
                    }
                }
                text.append("}")
                self.text = text.joined(separator: "\n") + "\n"
                self.lines = lines
            }
        }
    }

    extension Source.Swift.Conformance.Name {
        var label: Swift.String {
            switch self {
            case .sendable: "sendable"
            case .equatable: "equatable"
            case .hashable: "hashable"
            }
        }
    }

    extension Source.Swift.Conformance.Probe {

        public static let absent = "absent on this platform"
        public static let object = "ProbeObject"
        public static let alias = "ProbeAsked"
        public static let function = "probeGeneric"

        private static func generic(
            _ body: [Swift.String],
            in generics: Source.Swift.Conformance.Question.Generics,
            named name: Swift.String
        ) -> [Swift.String] {
            let types = generics.parameters.map { "_: \($0.prefix { $0 != ":" }).Type" }
            let clause = generics.constraints.isEmpty ? "" : " where " + generics.constraints.joined(separator: ", ")
            let header = "    func \(name)<\(generics.parameters.joined(separator: ", "))>(\(types.joined(separator: ", ")))\(clause) {"
            return [header] + body.map { "    " + $0 } + ["    }"]
        }

        private static func isMetatypeNamed(_ type: Swift.String) -> Swift.Bool {
            Source.Swift.Conformance.parts(Source.Swift.Conformance.unspecialized(type)).dropFirst()
                .contains { ["Protocol", "Type"].contains($0.filter { $0 != "`" }) }
        }
    }
#endif
