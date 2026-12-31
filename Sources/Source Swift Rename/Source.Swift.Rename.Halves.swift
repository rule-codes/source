#if SwiftSyntax
    internal import Source
    internal import Source_Swift

    extension Source.Swift.Rename {
        struct Halves {
            let before: Swift.Substring
            let after: Swift.Substring

            init?(_ text: Swift.Substring, around separator: Swift.String) {
                let halves = text.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false)
                guard halves.count == 2, let before = halves.first, let after = halves.last else { return nil }
                self.before = before
                self.after = after
            }
        }
    }
#endif
