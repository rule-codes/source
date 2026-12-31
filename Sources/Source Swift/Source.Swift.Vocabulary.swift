#if SwiftSyntax
    internal import Product_Macro
    public import Source

    extension Source.Swift {
        @Memberwise
        public struct Vocabulary: Sendable, Hashable {
            public var atoms: [Swift.String: Swift.String] = [:]
            public var wrapper: Swift.String? = nil
            public var texts: [Swift.String: Text] = [:]
            public var values: [Swift.String: Maker] = [:]
            public var conformers: [Swift.String: Maker] = [:]
            public var choice: Choice? = nil
        }
    }

    extension Source.Swift.Vocabulary {
        public func atom(_ type: Swift.String) -> Swift.String? {
            let plain = Source.Swift.unqualified(type)
            if let atom = atoms[plain] { return Maker(expression: atom).making(type) }
            guard let wrapper, plain.hasPrefix("\(wrapper)<"), plain.hasSuffix(">"),
                let arguments = Source.Swift.parts(Swift.String(plain.dropFirst(wrapper.count + 1).dropLast())),
                arguments.count == 2
            else { return nil }
            let underlying = Swift.String(arguments[1].drop { $0.isWhitespace })
            if let literal = Source.Swift.Standard.literals[underlying] { return literal.contains("(") ? nil : literal }
            return atoms[underlying].flatMap { $0.contains(Maker.type) ? nil : $0 }
        }
    }
#endif
