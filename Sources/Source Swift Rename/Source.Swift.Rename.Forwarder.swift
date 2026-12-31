#if SwiftSyntax
    internal import Product_Macro
    public import Source
    public import Source_Swift
    public import SwiftSyntax

    extension Source.Swift.Rename {
        @Memberwise
        public struct Forwarder: Sendable, Hashable {
            public let name: Swift.String
            public let target: Swift.String
            public let rewrite: Swift.Bool
            public let line: Swift.Int
        }
    }

    extension Source.Swift.Rename.Forwarder {
        public var key: Source.Swift.Rename.Forwarder.Key { .init(name: name, target: target, rewrite: rewrite) }

        public static func forwarding(_ attribute: AttributeSyntax, marker: Swift.String) -> (target: Swift.String, rewrite: Swift.Bool)? {
            guard attribute.attributeName.trimmedDescription == "available",
                case .availability(let arguments)? = attribute.arguments
            else { return nil }
            var deprecated = false
            var found: (target: Swift.String, rewrite: Swift.Bool)?
            for argument in arguments {
                switch argument.argument {
                case .token(let token):
                    if token.text == "deprecated" { deprecated = true }

                case .availabilityLabeledArgument(let labeled):
                    let value = Self.literal(labeled.value.trimmedDescription)
                    if labeled.label.text == "renamed" { found = (value, false) }
                    if labeled.label.text == "message", value.hasPrefix(marker) {
                        found = (Swift.String(value.dropFirst(marker.count)), true)
                    }

                default:
                    break
                }
            }
            guard deprecated else { return nil }
            return found
        }

        private static func literal(_ written: Swift.String) -> Swift.String {
            guard written.count >= 2, written.hasPrefix("\""), written.hasSuffix("\"") else { return written }
            return Swift.String(written.dropFirst().dropLast())
        }

        static func name(of declaration: DeclSyntax) -> Swift.String? {
            if let d = declaration.as(FunctionDeclSyntax.self) { return d.name.text.unquoted }
            if declaration.is(InitializerDeclSyntax.self) { return "init" }
            if declaration.is(SubscriptDeclSyntax.self) { return "subscript" }
            if let d = declaration.as(VariableDeclSyntax.self), d.bindings.count == 1,
                let pattern = d.bindings.first?.pattern.as(IdentifierPatternSyntax.self)
            {
                return pattern.identifier.text.unquoted
            }
            if let d = declaration.as(TypeAliasDeclSyntax.self) { return d.name.text.unquoted }
            if let d = declaration.asProtocol((any DeclGroupSyntax).self) as? any NamedDeclSyntax {
                return d.name.text.unquoted
            }
            if let d = declaration.as(EnumCaseDeclSyntax.self), d.elements.count == 1 {
                return d.elements.first?.name.text.unquoted
            }
            return nil
        }

        static func forwarder(_ declaration: DeclSyntax, marker: Swift.String, converter: SourceLocationConverter) -> Self? {
            guard let attributes = declaration.asProtocol((any WithAttributesSyntax).self)?.attributes,
                let name = Self.name(of: declaration)
            else { return nil }
            for element in attributes {
                guard let attribute = element.as(AttributeSyntax.self), let found = Self.forwarding(attribute, marker: marker) else { continue }
                let line = converter.location(for: declaration.positionAfterSkippingLeadingTrivia).line
                return .init(name: name, target: found.target, rewrite: found.rewrite, line: line)
            }
            return nil
        }
    }
#endif
