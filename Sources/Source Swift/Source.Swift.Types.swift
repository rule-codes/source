#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift {
        @Memberwise
        public struct Types: Sendable {
            public var shapes: [Swift.String: Shape] = [:]
            public var protocols: [Swift.String: [Swift.String]] = [:]
            public var primaries: [Swift.String: [Swift.String]] = [:]
            public var conformances: [Conformance] = []
            public var aliases: [Swift.String: (type: Swift.String, scope: Swift.String?)] = [:]
            public var generic: [Swift.String: [Swift.String]] = [:]
            public var levels: [Swift.String: [Swift.String]] = [:]
            public var declarations: [Declaration] = []
            public var modules: [Swift.String: Swift.String] = [:]
            public var values: [Swift.String: Swift.String] = [:]
            public var shadowing: [Swift.String: Swift.String] = [:]
            public var shared: Shared = .init()
        }
    }

    extension Source.Swift.Types {

        func names(_ type: Swift.String) -> Swift.Bool {
            let plain = Source.Swift.plain(type)
            return shapes[type] != nil || shapes[plain] != nil || aliases[plain] != nil || protocols[plain] != nil
        }

        public func selected(among declarations: [Source.Swift.Declaration]) -> [Swift.String] {
            Swift.Set(declarations.compactMap { $0.owner.map(Source.Swift.plain) }).filter { path in
                guard let dot = path.firstIndex(of: ".") else { return false }
                return shapes[path] != nil && shapes[Swift.String(path[..<dot])] == nil
            }.sorted()
        }

        public func canonical(_ key: Swift.String) -> Swift.String {
            guard !key.contains("<") else { return key }
            var components = key.split(separator: ".").map(Swift.String.init)
            for _ in 0..<8 {
                guard let resolved = resolved(components) else { break }
                components = resolved
            }
            return components.joined(separator: ".")
        }

        private func resolved(_ components: [Swift.String]) -> [Swift.String]? {
            var read: [Swift.String] = []
            var rest = components[...]
            while let component = rest.popFirst() {
                read.append(component)
                let path = read.joined(separator: ".")
                guard shapes[path] == nil, let alias = aliases[Source.Swift.plain(path)] else { continue }
                let target = Source.Swift.unqualified(alias.type)
                guard Source.Swift.masked(target).allSatisfy({ $0.isLetter || $0.isNumber || "_.`".contains($0) }) else { continue }
                let plain = Source.Swift.plain(target)
                let own = Source.Swift.plain(path)
                guard plain != own, !plain.hasSuffix(".\(own)"), !plain.hasPrefix("\(own).") else { continue }
                var scope = alias.scope.map { Source.Swift.unqualified($0).split(separator: ".").map(Swift.String.init) } ?? []
                while !scope.isEmpty, !names("\(scope.joined(separator: ".")).\(target.prefix { $0 != "." })") { scope.removeLast() }
                return scope + target.split(separator: ".").map(Swift.String.init) + rest
            }
            return nil
        }

        public mutating func merge(_ other: Self) {
            shapes.merge(other.shapes) { first, _ in first }
            protocols.merge(other.protocols) { first, _ in first }
            primaries.merge(other.primaries) { first, _ in first }
            conformances += other.conformances
            aliases.merge(other.aliases) { first, _ in first }
            generic.merge(other.generic) { first, _ in first }
            levels.merge(other.levels) { first, _ in first }
            declarations += other.declarations
            modules.merge(other.modules) { first, _ in first }
            values.merge(other.values) { first, _ in first }
            shadowing.merge(other.shadowing) { first, _ in first }
        }

        public static func shadowing(in text: Swift.String, module: Swift.String) -> [Swift.String: Swift.String] {
            let names = Source.Swift.standardNames.intersection(Source.Swift.types(in: text).shapes.keys)
            return names.reduce(into: [:]) { $0[$1] = module }
        }

        public static func known(in text: Swift.String, module: Swift.String, traits: Swift.Set<Swift.String> = []) -> Self {
            var types = Source.Swift.types(in: text)
            let ungated = Swift.Set(Source.Swift.declarations(in: text))
            types.declarations = Source.Swift.declarations(in: text, traits: traits).map { declaration in
                var declaration = declaration
                declaration.isGated = !ungated.contains(declaration)
                declaration.module = module
                return declaration
            }
            for owner in Swift.Set(types.declarations.compactMap(\.owner)) { types.modules[Source.Swift.plain(owner)] = module }
            return types
        }
    }
#endif
