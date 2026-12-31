#if SwiftSyntax
    import Source
    import Source_Swift

    extension Source.Swift.Vocabulary {
        static let sample = Self(
            atoms: ["Byte": "$0(bitPattern: 1)", "Cardinal": "1", "Ordinal": "1", "Rational": "1", "ASCII.Code": "65"],
            wrapper: "Tagged",
            texts: [
                "Email.Address": .init(text: "a@example.com"), "IETF.RFC.6531.Mailbox": .init(text: "a@example.com"),
                "IETF.RFC.3339.FullDate": .init(text: "2026-01-01"), "IETF.RFC.1123.Domain": .init(text: "example.com"),
                "Git.Ref.Name": .init(text: "refs/heads/main"), "Git.Object.ID": .init(text: "0123456789abcdef0123456789abcdef01234567"),
                "IETF.RFC.7515.Header": .init(label: "algorithm", text: "RS256"),
            ],
            values: [
                "HTTP.Body.Multipart.File": .init(
                    expression: "$0(name: \"a\", content: [Byte(bitPattern: 0x61)])",
                    imports: ["Byte", "HTTP", "HTTP_Router", "HTTP_Router_Multipart"]
                )
            ],
            conformers: [
                "HTTP.Interface": .init(
                    expression: "$0(sending: { (_: HTTP.Router.Request) async throws(Swift.Never) -> HTTP.Router.Response in "
                        + "HTTP.Router.Response(status: .ok, headers: [], content: [Byte(bitPattern: 0x7B), Byte(bitPattern: 0x7D)]) })",
                    imports: ["Byte", "HTTP", "HTTP_Router", "HTTP_Router_Interface"]
                )
            ],
            choice: .init(owner: "GraphQL.Fields", result: "GraphQL.Choice")
        )
    }
#endif
