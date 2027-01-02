#if SwiftSyntax
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Conformance {
        @Memberwise
        public struct Reading: Sendable, Hashable {
            public var subjects: [Subject] = []
            public var shapes: [Swift.String: [Swift.String]?] = [:]
            public var extensions: [Extension] = []
            public var requirements: [Swift.String: [Swift.String]] = [:]
            public var constraints: [Swift.String: [Swift.String]] = [:]
            public var classes: [Swift.String: Swift.String] = [:]
            public var stored: [Stored] = []
            public var marked: [Swift.String: Swift.Set<Swift.String>] = [:]
            public var equated: Swift.Set<Swift.String> = []
            public var clauses: [Swift.Int] = []
            public var importsSyntax: Swift.Bool = false
            public var protocols: Swift.Set<Swift.String> = []
            public var borrowed: [Swift.String: [Swift.String]?] = [:]
            public var reached: Swift.Set<Swift.String> = []
            public var conformers: [Source.Swift.Conformance.Conformer] = []
            public var modules: [Path::Path: Swift.Set<Swift.String>] = [:]
            public var aliases: [Swift.String: [Swift.String]] = [:]
            public var inherited: [Swift.String: Swift.Set<Swift.String>] = [:]
        }
    }

    extension Source.Swift.Conformance.Reading {
        public mutating func borrow(from whole: Self, libraries: [(reading: Self, module: Swift.String)]) {
            for (key, shape) in whole.shapes where shapes[key] == nil && Source.Swift.Conformance.standard[key] == nil {
                borrowed.updateValue(shape, forKey: key)
                requirements[key] = whole.requirements[key]
                constraints[key] = whole.constraints[key]
            }
            protocols = whole.protocols
            var found: [Source.Swift.Conformance.Conformer] = []
            let extended = Swift.Dictionary(whole.extensions.map { ($0.type, $0.protocols) }) { $0.union($1) }
            for library in libraries {
                for subject in library.reading.resolved
                where subject.condition == nil && subject.clause == nil && library.reading.parameters(of: subject) == [] {
                    let declared = subject.declared.union(extended[subject.key] ?? [])
                    guard !declared.isDisjoint(with: protocols), let type = library.reading.expression(of: subject, module: library.module)
                    else { continue }
                    found.append(.init(type: type, protocols: declared))
                }
            }
            let asked = Swift.Set(Source.Swift.Conformance.Name.allCases.map(\.spelled))
            conformers = found.sorted {
                let counts = ($0.protocols.intersection(asked).count, $1.protocols.intersection(asked).count)
                return counts.0 == counts.1 ? $0.type < $1.type : counts.0 > counts.1
            }
        }
    }

    extension Source.Swift.Conformance.Reading {
        static func qualified(_ required: Swift.String, within key: Swift.String, among known: Swift.Set<Swift.String>) -> Swift.String {
            let scope = Source.Swift.Conformance.parts(key)
            return required.split(separator: "&").map { term in
                let name = term.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let around = sequence(first: Swift.ArraySlice(scope)) { $0.count > 1 ? $0.dropLast() : nil }
                let found = around.lazy.map { ($0 + [name]).joined(separator: ".") }.first(where: known.contains)
                return found ?? name
            }.joined(separator: " & ")
        }

        public func unshaped(_ subject: Source.Swift.Conformance.Subject) -> [Swift.String] {
            Source.Swift.Conformance.path(subject.name).map(\.key).filter {
                shapes[$0] == nil && borrowed[$0] == nil && Source.Swift.Conformance.standard[$0] == nil
            }
        }

        public mutating func borrow(_ keys: Swift.Set<Swift.String>, beneath sources: [Self]) {
            let known = sources.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1.protocols.union($1.shapes.keys)) }
            let holding = sources.reduce(into: [Swift.String: [Self]]()) { holding, source in
                for key in source.shapes.keys { holding[key, default: []].append(source) }
            }
            for key in keys {
                let found = holding[key, default: []]
                guard let first = found.first, let shape = first.shapes[key], found.allSatisfy({ $0.shapes[key] == shape }) else { continue }
                borrowed.updateValue(shape, forKey: key)
                requirements[key] = first.requirements[key]?.map { Self.qualified($0, within: key, among: known) }
                constraints[key] = first.constraints[key]
                reached.insert(key)
            }
        }
    }

    extension Source.Swift.Conformance.Reading {
        public init(_ text: Swift.String, file: Path::Path, traits: Swift.Set<Swift.String> = []) {
            let reader = Source.Swift.Conformance.Reader(file: file, traits: traits, viewMode: .sourceAccurate)
            reader.walk(Parser.parse(source: text))
            self = reader.reading
        }

        public mutating func merge(_ other: Self) {
            subjects += other.subjects
            shapes.merge(other.shapes) { first, _ in first }
            extensions += other.extensions
            requirements.merge(other.requirements) { first, _ in first }
            constraints.merge(other.constraints) { first, _ in first }
            classes.merge(other.classes) { first, _ in first }
            stored += other.stored
            marked.merge(other.marked) { $0.union($1) }
            equated.formUnion(other.equated)
            protocols.formUnion(other.protocols)
            modules.merge(other.modules) { $0.union($1) }
            aliases.merge(other.aliases, uniquingKeysWith: +)
            inherited.merge(other.inherited) { $0.union($1) }
        }

        public var outside: Swift.Set<Swift.String> {
            resolved.reduce(into: []) { outside, subject in
                guard let root = Source.Swift.Conformance.path(subject.name).first, shapes[root.key] == nil else { return }
                outside.formUnion(modules[subject.file] ?? [])
            }
        }

        public var resolved: [Source.Swift.Conformance.Subject] {
            let names = Swift.Dictionary(stored.map { ($0.owner, $0.names) }) { $0.union($1) }
            return subjects.filter(\.inhabited).map { subject in
                var subject = subject
                subject.secret = names[subject.key].flatMap { marked[subject.key]?.intersection($0).min() }
                for written in extensions where written.type == subject.key {
                    subject.declared.formUnion(written.protocols)
                    if written.sendableWritten {
                        subject.sendableWritten = true
                        subject.written.append(written.written)
                    }
                }
                return subject
            }
        }

        public func expression(of subject: Source.Swift.Conformance.Subject, module: Swift.String) -> Swift.String? {
            let constraints = constraints(of: subject)
            return written(subject, module: module) { key, shape in
                shape.indices.map { index in
                    Source.Swift.Conformance.value(of: shape[index], meeting: constraints)
                        ?? argument(meeting: required(of: key, at: index, named: shape[index]))
                }
            }
        }

        public func generic(
            _ question: Source.Swift.Conformance.Question,
            module: Swift.String,
            after failure: Swift.String? = nil
        ) -> Source.Swift.Conformance.Question? {
            let isStandIn = failure.map { $0.contains("be equivalent") || Source.Swift.Conformance.Diagnostic.unmet($0) } == true
            let isBeneath = Source.Swift.Conformance.path(question.subject.name).contains { reached.contains($0.key) }
            var parameters: [Swift.String] = []
            let constraints = constraints(of: question.subject)
            var values: Swift.Set<Swift.String> = []
            var standard: [Swift.String] = []
            let type = written(question.subject, module: module) { key in
                guard let given = Source.Swift.Conformance.standardParameters[key] else { return nil }
                standard += given.map { "\($0.name): " + ($0.required + ["Swift.Sendable", "Swift.Hashable"]).joined(separator: " & ") }
                return given.map(\.name)
            } given: { key, shape in
                for (index, name) in shape.enumerated() where !name.hasPrefix(Source.Swift.Conformance.value) {
                    let required = required(of: key, at: index, named: name)
                    let met = Source.Swift.Conformance.unsuppressed(required)
                    let own = Swift.Set(met.map(Source.Swift.Conformance.key)).intersection(protocols)
                    guard own.isEmpty || isBeneath || isStandIn || !conformers.contains(where: { own.isSubset(of: $0.protocols) }) else { return nil }
                    parameters.append("\(name): " + (met.filter { !$0.isEmpty } + ["Swift.Sendable", "Swift.Hashable"]).joined(separator: " & "))
                }
                return shape.map { name in
                    guard let value = Source.Swift.Conformance.value(of: name, meeting: constraints) else { return name }
                    values.insert(Swift.String(name.dropFirst(Source.Swift.Conformance.value.count)))
                    return value
                }
            }
            parameters = standard + parameters
            guard let type, !parameters.isEmpty else { return nil }
            let asked = constraints.filter { values.isDisjoint(with: Source.Swift.Conformance.sides($0)) }
            return .init(
                subject: question.subject,
                conformance: question.conformance,
                type: type,
                generics: .init(parameters: parameters, constraints: asked.compactMap(Source.Swift.Conformance.unsuppressing))
            )
        }

        public func selected(
            _ question: Source.Swift.Conformance.Question,
            module: Swift.String,
            after answer: Source.Swift.Conformance.Answer
        ) -> Source.Swift.Conformance.Question? {
            guard case .unknown(let why) = answer, why.hasPrefix("ambiguous use of"), !question.type.contains("::"),
                shapes[module] != nil, Source.Swift.Conformance.path(question.subject.name).first?.key == module
            else { return nil }
            return .init(subject: question.subject, conformance: question.conformance, type: "\(module)::\(question.type)")
        }

        private func constraints(of subject: Source.Swift.Conformance.Subject) -> [Swift.String] {
            var seen: Swift.Set<Swift.String> = []
            return Source.Swift.Conformance.path(subject.name).flatMap { constraints[$0.key] ?? [] }.filter { seen.insert($0).inserted }
        }

        private func required(of key: Swift.String, at index: Swift.Int, named name: Swift.String) -> Swift.String {
            let written = requirements[key].map { $0.dropFirst(index).prefix(1).joined() } ?? ""
            let isClassed = extensions.contains { $0.type == key && $0.classed.contains(name) }
            return isClassed && Source.Swift.Conformance.unsuppressed(written).isEmpty ? "AnyObject" : written
        }

        private func written(
            _ subject: Source.Swift.Conformance.Subject,
            module: Swift.String,
            standard: (_ key: Swift.String) -> [Swift.String]? = { _ in nil },
            given arguments: (_ key: Swift.String, _ shape: [Swift.String]) -> [Swift.String]?
        ) -> Swift.String? {
            let path = Source.Swift.Conformance.path(subject.name)
            var written: [Swift.String] = []
            for (part, key) in path {
                let given: [Swift.String]
                if let shape = shapes[key] ?? borrowed[key] {
                    guard let shape, let found = arguments(key, shape) else { return nil }
                    given = found
                } else if part.contains("<") {
                    given = []
                } else {
                    given = standard(key) ?? Source.Swift.Conformance.standard[key] ?? []
                }
                written.append(given.isEmpty ? part : part + "<" + given.joined(separator: ", ") + ">")
            }
            let isOwn = path.first.map { shapes[$0.key] != nil && $0.key != module } == true
            return (isOwn ? "\(module)::" : "") + written.joined(separator: ".")
        }

        public func argument(meeting required: Swift.String) -> Swift.String {
            let names = required.split(separator: "&").map { Source.Swift.Conformance.key(Swift.String($0)) }
            if let found = names.compactMap(classNamed).first { return found }
            if names.contains("AnyObject") { return Source.Swift.Conformance.Probe.object }
            let own = Swift.Set(names).intersection(protocols)
            if !own.isEmpty, let conformer = conformers.first(where: { own.isSubset(of: $0.protocols) }) { return conformer.type }
            return Source.Swift.Conformance.argument(meeting: required)
        }

        public func classed(_ subject: Source.Swift.Conformance.Subject) -> Swift.Bool {
            Source.Swift.Conformance.path(subject.name).lazy.flatMap { requirements[$0.key] ?? [] }.contains { required in
                required.split(separator: "&").lazy.map { Source.Swift.Conformance.key(Swift.String($0)) }
                    .contains { $0 == "AnyObject" || classNamed($0) != nil }
            }
        }

        private func classNamed(_ name: Swift.String) -> Swift.String? {
            if let exact = classes[name] { return exact }
            return classes.keys.lazy.filter { $0.hasSuffix(".\(name)") }.min().flatMap { classes[$0] }
        }

        public func parameters(of subject: Source.Swift.Conformance.Subject) -> [Swift.String]? {
            var all: [Swift.String] = []
            for (_, key) in Source.Swift.Conformance.path(subject.name) {
                guard let shape = shapes[key] ?? borrowed[key] else { continue }
                guard let shape else { return nil }
                all += shape.filter { !$0.hasPrefix(Source.Swift.Conformance.value) }
            }
            return all
        }
    }

    extension Source.Swift.Conformance.Reading {
        public func held(
            of subject: Source.Swift.Conformance.Subject,
            for conformance: Source.Swift.Conformance.Name
        ) -> [(holding: Source.Swift.Conformance.Holding, name: Swift.String)] {
            let types = Swift.Dictionary(stored.map { ($0.owner, $0.types) }, uniquingKeysWith: +)
            let extended = Swift.Dictionary(extensions.map { ($0.type, $0.protocols) }) { $0.union($1) }
            var seen: Swift.Set<Swift.String> = [subject.key]
            var owners = [subject.key]
            var found: [(holding: Source.Swift.Conformance.Holding, name: Swift.String)] = []
            var index = 0
            while index < owners.count {
                let owner = owners[index]
                index += 1
                var written = (types[owner] ?? []).map { (scope: owner, type: $0) }
                var expanded: Swift.Set<Swift.String> = []
                var next = 0
                while next < written.count {
                    let (scope, type) = written[next]
                    next += 1
                    var parts = Source.Swift.Conformance.parts(Source.Swift.Conformance.key(Source.Swift.Conformance.unspecialized(type)))
                    if parts.count > 1, Source.Swift.Conformance.Foreign.modules.contains(parts[0]) { parts.removeFirst() }
                    let name = parts.joined(separator: ".")
                    if let (alias, named) = Self.declaration(of: name, in: scope, among: aliases) {
                        if expanded.insert(alias).inserted { written += named.map { (scope: alias, type: $0) } }
                    } else if let (own, _) = Self.declaration(of: name, in: scope, among: types) {
                        let declared = (inherited[own] ?? []).union(extended[own] ?? [])
                        if declared.isDisjoint(with: conformance.declaring), seen.insert(own).inserted { owners.append(own) }
                    } else if parts.count == 1, shapes[name] == nil, !protocols.contains(name), !Self.words.contains(name) {
                        found.append((.init(owner: owner, type: type), name))
                    }
                }
            }
            return found
        }

        private static let words: Swift.Set<Swift.String> = ["Any", "AnyObject", "Self", "Type", "Protocol"]

        private static func declaration(of name: Swift.String, in scope: Swift.String, among known: [Swift.String: [Swift.String]]) -> (key: Swift.String, value: [Swift.String])? {
            var outer = scope.split(separator: ".")
            while !outer.isEmpty {
                let nested = outer.joined(separator: ".") + ".\(name)"
                if let value = known[nested] { return (nested, value) }
                outer = outer.dropLast()
            }
            if let value = known[name] { return (name, value) }
            return name.contains(".") ? known.lazy.filter { $0.key.hasSuffix(".\(name)") }.min { $0.key < $1.key } : nil
        }
    }
    extension Source.Swift.Conformance {
        static let value = "let "

        static let standard: [Swift.String: [Swift.String]] = [
            "Array": ["Swift.Int"], "ArraySlice": ["Swift.Int"], "ContiguousArray": ["Swift.Int"], "Set": ["Swift.Int"], "Optional": ["Swift.Int"],
            "Dictionary": ["Swift.Int", "Swift.Int"], "CollectionOfOne": ["Swift.Int"], "EmptyCollection": ["Swift.Int"], "Range": ["Swift.Int"],
            "ClosedRange": ["Swift.Int"], "Slice": ["Swift.Array<Swift.Int>"], "Result": ["Swift.Int", "Swift.Never"],
        ]

        static let standardParameters: [Swift.String: [(name: Swift.String, required: [Swift.String])]] = [
            "Array": [("Element", [])], "ArraySlice": [("Element", [])], "ContiguousArray": [("Element", [])], "Set": [("Element", [])],
            "Optional": [("Wrapped", [])], "Dictionary": [("Key", []), ("Value", [])], "CollectionOfOne": [("Element", [])],
            "EmptyCollection": [("Element", [])], "Range": [("Bound", ["Swift.Comparable"])], "ClosedRange": [("Bound", ["Swift.Comparable"])],
            "Slice": [("Base", ["Swift.Collection"])], "Result": [("Success", []), ("Failure", ["Swift.Error"])],
        ]

        static func argument(meeting required: Swift.String) -> Swift.String {
            let names = required.split(separator: "&").map { key(Swift.String($0)) }
            if names.contains("Error") { return "Swift.Never" }
            if names.contains(where: { $0.contains("FloatingPoint") }) { return "Swift.Double" }
            if let found = names.compactMap({ standardArguments[$0] }).first { return found }
            return "Swift.Int"
        }

        static let standardArguments: [Swift.String: Swift.String] = [
            "StringProtocol": "Swift.String", "UnsignedInteger": "Swift.UInt",
            "Sequence": "Swift.Array<Swift.Int>", "Collection": "Swift.Array<Swift.Int>",
            "BidirectionalCollection": "Swift.Array<Swift.Int>", "RandomAccessCollection": "Swift.Array<Swift.Int>",
            "MutableCollection": "Swift.Array<Swift.Int>", "RangeReplaceableCollection": "Swift.Array<Swift.Int>",
            "Clock": "Swift.ContinuousClock", "InstantProtocol": "Swift.ContinuousClock.Instant",
        ]

        static func unsuppressed(_ required: Swift.String) -> [Swift.String] {
            required.split(separator: "&").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                .filter { !$0.isEmpty && !$0.hasPrefix("~") }
        }

        static func sides(_ constraint: Swift.String) -> [Swift.String] {
            guard let equals = constraint.firstRange(of: "==") else { return [] }
            return [constraint[..<equals.lowerBound], constraint[equals.upperBound...]].map { $0.filter { !$0.isWhitespace } }
        }

        static func value(of parameter: Swift.String, meeting constraints: [Swift.String]) -> Swift.String? {
            guard parameter.hasPrefix(value) else { return nil }
            let name = Swift.String(parameter.dropFirst(value.count))
            let equal = constraints.lazy.map(sides).filter { $0.contains(name) }.joined()
            return equal.first { $0.first?.isNumber == true || $0.hasPrefix("-") } ?? "1"
        }

        static func unsuppressing(_ constraint: Swift.String) -> Swift.String? {
            guard !constraint.contains("=="), let colon = constraint.firstRange(of: ": ") else { return constraint }
            let required = unsuppressed(Swift.String(constraint[colon.upperBound...]))
            return required.isEmpty ? nil : "\(constraint[..<colon.lowerBound]): \(required.joined(separator: " & "))"
        }

        static func parts(_ name: Swift.String) -> [Swift.String] {
            var parts: [Swift.String] = []
            var part = ""
            var raw = false
            for character in name {
                if character == "`" { raw = !raw }
                if character == ".", !raw {
                    parts.append(part)
                    part = ""
                } else if raw || !character.isWhitespace {
                    part.append(character)
                }
            }
            return (parts + [part]).filter { !$0.isEmpty }
        }

        static func path(_ name: Swift.String) -> [(part: Swift.String, key: Swift.String)] {
            var outer: [Swift.String] = []
            return parts(name).map { part in
                outer.append(part)
                return (part, key(outer.joined(separator: ".")))
            }
        }

        static func unspecialized(_ type: Swift.String) -> Swift.String {
            var depth = 0
            return type.filter { character in
                if character == "<" { depth &+= 1 }
                defer { if character == ">", depth > 0 { depth -= 1 } }
                return depth == 0
            }
        }
    }
#endif
