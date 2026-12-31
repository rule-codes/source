#if SwiftSyntax
    import Source
    import Source_Swift
    import Testing

    @Suite
    struct `Source.Swift.values Tests` {
        @Test
        func `the static values stated by hand are read, the first of each type`() {
            let source = """
                enum Values {
                    static let token: Token = Token(1)
                    static var second: Token = Token(2)
                    let member: Box = Box()
                    static let untyped = Box()
                    static var computed: Box { Box() }
                    static let a: A = A(), b: B = B()
                }
                """
            #expect(Source.Swift.values(in: source) == ["Token": "Token(1)", "A": "A()", "B": "B()"])
        }
    }
#endif
