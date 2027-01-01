#if SwiftSyntax
    internal import Product_Macro
    public import Source
    internal import Standard_Library_Extensions

    extension Source.Swift {
        @Memberwise
        public struct Plan: Sendable, Hashable {
            public var values: [Value]
            public var calls: [Call]
            public var refusals: [Refusal]
            public var imports: [Swift.String] = []
            public var growth: [Growth] = []
            public var unsized: [Refusal] = []
        }
    }

    extension Source.Swift.Plan {
        public func bare(under test: Swift.String) -> [Swift.String] {
            var named = Swift.Set(calls.filter { $0.test == test }.flatMap(\.uses) + growth.filter { $0.test == test }.flatMap(\.uses))
            for value in values.reversed() where named.contains(value.name) { named.formUnion(value.uses) }
            return values.filter { named.contains($0.name) }.compactMap(\.bare)
        }

        public func removing(values removed: Swift.Set<Swift.String>, calls failed: Swift.Set<Swift.String>) -> Self {
            var gone = removed
            var changed = true
            while changed {
                changed = false
                for value in values where !gone.contains(value.name) && value.uses.contains(where: gone.contains) {
                    gone.insert(value.name)
                    changed = true
                }
            }
            let kept = calls.filter { !failed.contains($0.test) && !$0.uses.contains(where: gone.contains) }
            let grown = growth.filter { !failed.contains($0.test) && !$0.uses.contains(where: gone.contains) }
            let named = Swift.Set(kept.flatMap(\.uses) + grown.flatMap(\.uses))
            var needed = named
            for value in values.reversed() where needed.contains(value.name) { needed.formUnion(value.uses) }
            return .init(
                values: values.filter { !gone.contains($0.name) && needed.contains($0.name) },
                calls: kept,
                refusals: refusals,
                imports: imports,
                growth: grown,
                unsized: unsized
            )
        }
    }

    extension Source.Swift.Plan {
        public func selecting(members messages: [Swift.String: Swift.String], of module: Swift.String) -> Self {
            func selected(_ expression: Swift.String, under test: Swift.String) -> Swift.String {
                guard let message = messages[test], message.hasPrefix("ambiguous use of '"),
                    let name = message.split(separator: "'").dropFirst().first
                else { return expression }
                return expression.replacing(".\(name)", with: ".\(module)::\(name)") { _, after in
                    after.first.map { !$0.isLetter && !$0.isNumber && $0 != "_" } ?? true
                }
            }
            var copy = self
            copy.calls = calls.map { call in
                .init(
                    test: call.test,
                    expression: selected(call.expression, under: call.test),
                    expected: call.expected,
                    uses: call.uses,
                    declaration: call.declaration,
                    setup: call.setup,
                    forwarded: call.forwarded.map { selected($0, under: call.test) },
                    allowed: call.allowed,
                    identity: call.identity,
                    labels: call.labels,
                    values: call.values
                )
            }
            copy.growth = growth.map { call in
                var call = call
                call.sizes = call.sizes.map { sized in
                    .init(size: sized.size, expression: selected(sized.expression, under: call.test), uses: sized.uses, setup: sized.setup)
                }
                return call
            }
            return copy
        }
    }
#endif
