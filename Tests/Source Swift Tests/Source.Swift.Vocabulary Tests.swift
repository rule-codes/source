#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.Vocabulary Tests` {
        @Test(
            arguments: [
                ("Byte", "Byte(bitPattern: 1)"), ("Kit::Byte", "Kit::Byte(bitPattern: 1)"), ("Ordinal", "1"), ("Tagged<Kit, Int>", "1"),
                ("Tagged<Kit, ASCII.Code>", "65"), ("Tagged<Kit, Byte>", nil), ("Tagged<Kit, Shelf>", nil), ("Tagged<Kit, Hasher>", nil),
                ("Tagged<Kit>", nil), ("Tagged<Kit>, Int>", nil), ("Tagged<Kit<, Int>", nil), ("Tagged<(A) -> B, Int>", "1"), ("Tagged<Kit, Int>.Index", nil), ("Tagged", nil),
                ("Untagged<Kit, Int>", nil), ("", nil),
            ] as [(Swift.String, Swift.String?)]
        )
        func `an atom, and a tag over what a literal makes, are made from a literal`(type: Swift.String, expression: Swift.String?) {
            #expect(Source.Swift.Vocabulary.sample.atom(type) == expression)
        }
    }
#endif
