#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift
    internal import SwiftSyntax

    extension Source.Swift.Rename.Forwarder {
        @Memberwise
        public struct Key: Sendable, Hashable {
            public let name: Swift.String
            public let target: Swift.String
            public let rewrite: Swift.Bool

            public init(_ site: Source.Swift.Rename.Site) {
                self.init(name: Source.Swift.Rename.Name(site.old).last, target: site.new, rewrite: site.rewrite)
            }
        }
    }
#endif
