#if SwiftSyntax
    import Cardinal
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Plan.Growth Tests` {
        static func growth(_ count: Int) -> Source.Swift.Plan.Growth {
            .init(test: "a", declaration: "b", sizes: (0..<count).map { .init(size: $0, expression: "", uses: ["x", "y\($0)"], setup: []) })
        }

        @Test(arguments: [(0 as Cardinal, 3, false), (1, 3, false), (2, 2, true), (3, 3, false), (9, 3, false)])
        func `sizes are dropped down to two and not further`(count: Cardinal, left: Int, isKept: Bool) {
            var growth = Self.growth(3)
            #expect(growth.keep(first: count) == isKept)
            #expect(growth.sizes.map(\.size) == Swift.Array(0..<left))
        }

        @Test
        func `each value the sizes use is named once`() {
            #expect(Self.growth(3).uses == ["x", "y0", "y1", "y2"])
        }
    }
#endif
