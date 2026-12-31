#if SwiftSyntax
    internal import Path
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public struct Foreign: Sendable, Hashable {
            public let text: Swift.String
            public let lines: [Swift.Int: Swift.String]

            public init(asking names: Swift.Set<Swift.String>) {
                var text: [Swift.String] = []
                var lines: [Swift.Int: Swift.String] = [:]
                for (index, module) in Self.modules.enumerated() {
                    text += ["\(index == 0 ? "#if" : "#elseif") canImport(\(module))", "import \(module)"]
                    for (number, name) in (names.sorted() + [Self.absent]).enumerated() {
                        text.append("typealias ForeignAsked\(number) = \(module)::`\(name)`")
                        lines[text.count] = name
                    }
                }
                text.append("#endif")
                self.text = text.joined(separator: "\n") + "\n"
                self.lines = lines
            }
        }
    }

    extension Source.Swift.Conformance.Foreign {
        public static let marker = "a type of the platform's C library, whose layout differs per platform, so a conformance that holds here may not hold on another"

        static let modules = ["Darwin", "Glibc", "Musl", "Android", "WinSDK"]

        static let absent = "ForeignAbsent"

        public func declared(in diagnostics: [Source.Swift.Conformance.Diagnostic]) -> Swift.Set<Swift.String>? {
            var refused: Swift.Set<Swift.String> = []
            for diagnostic in diagnostics where diagnostic.error && diagnostic.file.description.hasSuffix("ConformanceProbe/Probe.swift") {
                guard let name = lines[diagnostic.line],
                    ["is not imported through module", "cannot find type", "no type named"].contains(where: diagnostic.message.contains)
                else { continue }
                refused.insert(name)
            }
            guard refused.contains(Self.absent) else { return nil }
            return Swift.Set(lines.values).subtracting(refused)
        }
    }
#endif
