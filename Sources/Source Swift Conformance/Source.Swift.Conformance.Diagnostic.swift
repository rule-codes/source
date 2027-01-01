#if SwiftSyntax
    internal import ECMA_48
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Diagnostic: Sendable, Hashable {
            public let file: Path::Path
            public let line: Swift.Int
            public let error: Swift.Bool
            public let message: Swift.String
        }
    }

    extension Source.Swift.Conformance.Diagnostic {
        public static func all(in output: Swift.String) -> [Self] {
            var seen: Swift.Set<Self> = []
            var found: [Self] = []
            for line in ECMA.`48`.Control.stripping(output).split(separator: "\n") {
                for (marker, error) in [(": error: ", true), (": warning: ", false)] {
                    guard let range = line.firstRange(of: marker) else { continue }
                    let place = line[..<range.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
                    guard let column = place.last, Swift.Int(column) != nil, let number = place.dropLast().last.flatMap({ Swift.Int($0) }) else { continue }
                    let file = place.dropLast(2).joined(separator: ":").drop { $0.isWhitespace }
                    guard let path = Path::Path(checking: Swift.String(file)) else { continue }
                    let diagnostic = Self(file: path, line: number, error: error, message: Swift.String(line[range.upperBound...]))
                    if seen.insert(diagnostic).inserted { found.append(diagnostic) }
                }
            }
            return found
        }

        public func refuses(_ conformance: Source.Swift.Conformance.Name) -> Swift.Bool {
            message.contains("conform to the '\(conformance.spelled)' protocol") || message.contains("conform to '\(conformance.spelled)'")
                || message.contains("conform to protocol '\(conformance.spelled)'")
        }

        public func withdraws(_ conformance: Source.Swift.Conformance.Name, of type: Swift.String) -> Swift.Bool {
            let opening = "conformance of '"
            guard message.hasPrefix(opening), let end = message.firstRange(of: "' to '\(conformance.spelled)' is unavailable") else { return false }
            let named = Source.Swift.Conformance.unspecialized(Swift.String(message[..<end.lowerBound].dropFirst(opening.count)))
            return Source.Swift.Conformance.parts(named).last.map(Source.Swift.Conformance.key) == type
        }

        public static func unmet(_ message: Swift.String, given others: [Swift.String] = []) -> Swift.Bool {
            let given = ["Int", "Double", "Never", "String", "UInt", "[Int]", "ContinuousClock"] + others
            let requirement =
                message.contains("does not conform to protocol") || message.contains("be equivalent")
                || message.contains("requires that") || message.contains("is not a member type of")
            return requirement
                && given.contains { name in
                    ["'\(name)'", "'\(name).", "'Swift.\(name)'", "'Swift.\(name)."].contains { message.contains($0) }
                }
        }

        public func qualified(among keys: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            var found: Swift.Set<Swift.String> = []
            for (written, isGeneric) in Self.names(in: message) {
                var trimmed = Swift.Substring(written)
                while let last = trimmed.last, last == "." || last == ":" { trimmed = trimmed.dropLast() }
                guard isGeneric || trimmed.contains(".") || trimmed.contains("::") else { continue }
                let parts = Source.Swift.Conformance.key(Swift.String(trimmed)).split(separator: ".")
                let tails = sequence(first: Swift.ArraySlice(parts)) { $0.count > 1 ? $0.dropFirst() : nil }.lazy.map { $0.joined(separator: ".") }
                if let key = tails.first(where: keys.contains) { found.insert(key) }
            }
            return found
        }

        static func names(in text: Swift.String) -> [(written: Swift.String, isGeneric: Swift.Bool)] {
            var names: [(written: Swift.String, isGeneric: Swift.Bool)] = []
            var outer: [Swift.String] = []
            var name = (written: "", isGeneric: false)
            for character in text.split(separator: "->").joined(separator: " ") {
                if character.isLetter || character.isNumber || "_.:`".contains(character) {
                    name.written.append(character)
                } else if character == "<" {
                    outer.append(name.written)
                    name = ("", false)
                } else {
                    names.append(name)
                    name = ("", false)
                    if character == ">", let generic = outer.popLast() { name = (generic, true) }
                }
            }
            return names + [name] + outer.map { ($0, true) }
        }

        var unsendable: Swift.String? {
            let openings = ["non-Sendable type '", "non-'Sendable' type '"]
            let found = openings.lazy.compactMap { opening in message.firstRange(of: opening).map { message[$0.upperBound...] } }.first
            let refused = message.hasPrefix("type '") && refuses(.sendable) ? message.dropFirst("type '".count) : nil
            guard let rest = found ?? refused, let end = rest.firstIndex(of: "'") else { return nil }
            return Source.Swift.Conformance.key(Source.Swift.Conformance.unspecialized(Swift.String(rest[..<end])))
        }

        public var sendableSubject: Swift.String? {
            guard let range = message.firstRange(of: "'Sendable'-conforming ") else { return nil }
            let rest = message[range.upperBound...].drop { $0 != "'" }.dropFirst()
            guard let end = rest.firstIndex(of: "'") else { return nil }
            return Swift.String(rest[..<end])
        }
    }
#endif
