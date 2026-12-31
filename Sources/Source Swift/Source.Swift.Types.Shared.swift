#if SwiftSyntax
    public import Source

    extension Source.Swift.Types {
        public struct Shared: Sendable, Hashable {
            public let makers: [Swift.String: Swift.Int]
            public let conformers: [Swift.String: Swift.Int]

            public init(makers: [Swift.String] = [], conformers: [Swift.String] = []) {
                self.makers = Self.ranks(makers)
                self.conformers = Self.ranks(conformers)
            }
        }
    }

    extension Source.Swift.Types.Shared {
        public typealias Read = (declarations: [Source.Swift.Declaration], types: Source.Swift.Types)

        public init(original: Read, fork: Read) {
            func makers(_ read: Read) -> [Swift.String] { (read.declarations + read.types.declarations).map(Self.name) }
            func conformers(_ read: Read) -> [Swift.String] { Source.Swift.conformers(read.declarations, types: read.types) }
            let (made, conformed) = (Swift.Set(makers(fork)), Swift.Set(conformers(fork)))
            self.init(makers: makers(original).filter(made.contains), conformers: conformers(original).filter(conformed.contains))
        }

        public var text: Swift.String {
            [makers, conformers].map { ranks in
                ranks.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key).joined(separator: "\n")
            }.joined(separator: "\n\n")
        }

        static func name(_ declaration: Source.Swift.Declaration) -> Swift.String {
            Source.Swift.unqualified(Source.Swift.Declaration.signature(of: declaration.identity))
        }

        func contains(_ declaration: Source.Swift.Declaration) -> Swift.Bool { makers[Self.name(declaration)] != nil }

        func ordered(_ declarations: [Source.Swift.Declaration]) -> [Source.Swift.Declaration] {
            Self.ordered(declarations) { makers[Self.name($0)] }
        }

        func ordered(_ candidates: [Source.Swift.Standard.Candidate]) -> [Source.Swift.Standard.Candidate] {
            Self.ordered(candidates) { conformers[$0.spelled] }
        }

        private static func ordered<Item>(_ items: [Item], rank: (Item) -> Swift.Int?) -> [Item] {
            items.enumerated().map { (place: $0.offset, item: $0.element, rank: rank($0.element) ?? Swift.Int.max) }
                .sorted { ($0.rank, $0.place) < ($1.rank, $1.place) }.map(\.item)
        }

        private static func ranks(_ names: [Swift.String]) -> [Swift.String: Swift.Int] {
            Swift.Dictionary(names.enumerated().map { ($0.element, $0.offset) }) { first, _ in first }
        }
    }
#endif
