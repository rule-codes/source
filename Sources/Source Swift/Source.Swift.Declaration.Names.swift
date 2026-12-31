#if SwiftSyntax
    public import Source

    extension Source.Swift.Declaration {
        public struct Names: Sendable, Hashable {
            private let overloaded: Swift.Set<Swift.String>
            private let constrained: Swift.Set<Swift.String>
        }
    }

    extension Source.Swift.Declaration.Names {
        public init(_ declarations: [Source.Swift.Declaration]) {
            let live = declarations.filter { $0.kind != .enumCase && !$0.stored && !$0.isExcluded }
            var spellings: Swift.Set<Swift.String> = []
            var overloaded: Swift.Set<Swift.String> = []
            var clauses: [Swift.String: Swift.Set<Swift.String>] = [:]
            for declaration in live {
                if !spellings.insert(declaration.spelled).inserted { overloaded.insert(declaration.spelled) }
                clauses[declaration.signature, default: []].insert(declaration.constrained)
            }
            self.overloaded = overloaded
            self.constrained = Swift.Set(clauses.filter { $0.value.count > 1 }.keys)
        }

        public func name(of declaration: Source.Swift.Declaration) -> Swift.String {
            if constrained.contains(declaration.signature) { return declaration.constrained }
            return overloaded.contains(declaration.spelled) ? declaration.signature : declaration.spelled
        }

        func records(of declaration: Source.Swift.Declaration) -> [Swift.String] {
            var records = [declaration.constrained]
            if !constrained.contains(declaration.signature) {
                records.append(declaration.signature)
                if !overloaded.contains(declaration.spelled) { records.append(declaration.spelled) }
            }
            return records.map(Source.Swift.Declaration.compared)
        }
    }
#endif
