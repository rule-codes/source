#if SwiftSyntax
    internal import Source
    internal import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Rename {

        struct Missing: Swift.Error {
            let index: Swift.Int
        }
    }
#endif
