#if SwiftSyntax
    extension Swift.String {
        var unquoted: Swift.String { filter { $0 != "`" } }
    }
#endif
