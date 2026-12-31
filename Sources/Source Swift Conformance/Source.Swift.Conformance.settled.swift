#if SwiftSyntax
    public import Source
    public import Source_Swift

    extension Source.Swift.Conformance {
        public static func settled<Item: Swift.Hashable, Failure: Swift.Error>(
            _ items: [Item],
            kept: [Item] = [],
            proof: ([Item]) async throws(Failure) -> Swift.String?
        ) async throws(Failure) -> (kept: [Item], refused: [Item: Swift.String]) {
            guard let last = items.last else { return ([], [:]) }
            guard let failure = try await proof(kept + items) else { return (items, [:]) }
            guard items.count > 1 else { return ([], [last: failure]) }
            let middle = items.count / 2
            let first = try await settled(Swift.Array(items.prefix(middle)), kept: kept, proof: proof)
            let second = try await settled(Swift.Array(items.dropFirst(middle)), kept: kept + first.kept, proof: proof)
            return (first.kept + second.kept, first.refused.merging(second.refused) { first, _ in first })
        }
    }
#endif
