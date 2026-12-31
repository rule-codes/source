#if SwiftSyntax
    import Source
    import Source_Identity
    import Testing

    @Suite struct `Source.Identity Tests` {
        @Test func `the digest is the first 16 digits of the SHA-256 of the text`() {
            #expect(Source.Identity(["A"], code: ["abc"]).digest.description == "ba7816bf8f01cfea")
            #expect(Source.Identity(["A"], code: ["a", "b"]).digest != Source.Identity(["A"], code: ["ab"]).digest)
        }

        @Test func `the name joins the parts that are not empty`() {
            #expect(Source.Identity(["A.swift", "", "f"], code: ["a"]).name == "A.swift f")
        }

        @Test func `an identity written by its name and digest is the one made from the text`() {
            #expect(Source.Identity(name: "A", digest: "ba7816bf8f01cfea") == Source.Identity(["A"], code: ["abc"]))
        }
    }
#endif
