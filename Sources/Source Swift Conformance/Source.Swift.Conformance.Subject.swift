#if SwiftSyntax
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Identity
    public import Source_Swift

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Subject: Sendable, Hashable {
            public let name: Swift.String
            public let kind: Kind
            public let file: Path::Path
            @Default(false)
            public let frozen: Swift.Bool
            @Default([])
            public let parameters: [Swift.String]?
            @Default(true)
            public let inhabited: Swift.Bool
            @Default(nil)
            public let condition: Swift.String?
            @Default(nil)
            public let clause: Swift.Int?
            @Default(nil)
            public let nested: Swift.String?
            @Default(false)
            public let holdsWeakly: Swift.Bool
            @Default(false)
            public let deinitializes: Swift.Bool
            @Default([])
            public let attributes: Swift.Set<Swift.String>
            public var declared: Swift.Set<Swift.String> = []
            public var sendableWritten: Swift.Bool = false
            public var written: [Swift.String] = []
            public var secret: Swift.String?
        }
    }

    extension Source.Swift.Conformance.Subject {
        public var key: Swift.String { Source.Swift.Conformance.key(name) }

        public var simple: Swift.String {
            key.split(separator: ".").suffix(1).joined()
        }

        public func asks(_ conformance: Source.Swift.Conformance.Name) -> Swift.Bool {
            !(holdsWeakly || deinitializes || secret != nil) || conformance == .sendable
        }

        public var identity: Source.Identity {
            .init([file.description, key, "declared Sendable"], code: written.sorted())
        }

        var givers: Swift.Set<Swift.String> {
            attributes.union(declared).subtracting([Source.Swift.Conformance.Name.sendable.spelled])
        }

        public func declares(_ conformance: Source.Swift.Conformance.Name) -> Swift.Bool {
            !declared.isDisjoint(with: conformance.declaring)
        }
    }

    extension Source.Swift.Conformance {
        public static func key(_ written: Swift.String) -> Swift.String {
            var raw = false
            var text = written.filter { character in
                if character == "`" {
                    raw = !raw
                    return false
                }
                return raw || !character.isWhitespace
            }
            while let range = text.firstRange(of: "::") {
                let before = text[..<range.lowerBound].reversed().drop { $0.isLetter || $0.isNumber || $0 == "_" }.reversed()
                text = Swift.String(before) + text[range.upperBound...]
            }
            while text.hasPrefix("Swift.") { text = Swift.String(text.dropFirst("Swift.".count)) }
            return text
        }
    }
#endif
