#if SwiftSyntax
    internal import Path
    internal import Product_Macro
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Holding: Sendable, Hashable {
            public let owner: Swift.String
            public let type: Swift.String
        }
    }

    extension Source.Swift.Conformance.Holding {
        public static let marker = "a syntax node is compared by its identity"

        public static func asked(in text: Swift.String, without answered: Swift.Set<Self>) -> (text: Swift.String, lines: [Swift.Int: Self]) {
            let bytes = Swift.Array(text.utf8)
            var output = ""
            var lines: [Swift.Int: Self] = [:]
            var start = 0
            var line = 1
            func write(_ part: Swift.String) {
                output += part
                line &+= part.utf8.count { $0 == Swift.UInt8(ascii: "\n") }
            }
            for stored in Source.Swift.Conformance.Reading(text, file: "Asked.swift").stored.sorted(by: { $0.end < $1.end }) {
                var seen = answered
                let holdings = stored.types.map { Self(owner: stored.owner, type: $0) }.filter { seen.insert($0).inserted }
                guard !holdings.isEmpty else { continue }
                write(Swift.String(decoding: bytes.prefix(Swift.max(stored.end, 0)).dropFirst(Swift.max(start, 0)), as: Swift.UTF8.self))
                start = stored.end
                write("\n@available(*, deprecated, message: \"\(marker)\") private static func conformanceNode<T: SwiftSyntax::SyntaxProtocol>(_: T.Type) {}\n")
                write("private static func conformanceNode<T: ~Swift.Copyable & ~Swift.Escapable>(_: T.Type) {}\n")
                write("private static func conformanceNodes() {\n")
                for holding in holdings {
                    lines[line] = holding
                    write("conformanceNode((\(holding.type.split(whereSeparator: \.isNewline).joined(separator: " "))).self)\n")
                }
                write("}\n")
            }
            write(Swift.String(decoding: bytes.dropFirst(Swift.max(start, 0)), as: Swift.UTF8.self))
            return (output, lines)
        }
    }

    extension Source.Swift.Conformance.Reading {
        public func node(of subject: Source.Swift.Conformance.Subject, among nodes: Swift.Set<Source.Swift.Conformance.Holding>) -> Source.Swift.Conformance.Holding? {
            let types = Swift.Dictionary(stored.map { ($0.owner, $0.types) }, uniquingKeysWith: +)
            var seen: Swift.Set<Swift.String> = [subject.key]
            var owners = [subject.key]
            while !owners.isEmpty {
                var next: [Swift.String] = []
                for (owner, held) in owners.compactMap({ owner in types[owner].map { (owner, $0) } }) {
                    for type in held {
                        let holding = Source.Swift.Conformance.Holding(owner: owner, type: type)
                        if nodes.contains(holding) { return holding }
                        guard let own = Self.resolved(type, in: owner, among: types), !equated.contains(own), seen.insert(own).inserted else { continue }
                        next.append(own)
                    }
                }
                owners = next
            }
            return nil
        }

        private static func resolved(_ type: Swift.String, in owner: Swift.String, among types: [Swift.String: [Swift.String]]) -> Swift.String? {
            let name = Source.Swift.Conformance.key(Source.Swift.Conformance.unspecialized(type))
            var scope = owner.split(separator: ".")
            while !scope.isEmpty {
                let nested = scope.joined(separator: ".") + ".\(name)"
                if types[nested] != nil { return nested }
                scope = scope.dropLast()
            }
            return types[name] == nil ? nil : name
        }
    }
#endif
