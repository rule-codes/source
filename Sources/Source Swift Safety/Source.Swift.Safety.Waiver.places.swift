#if SwiftSyntax
    internal import Path
    public import Source
    public import Source_Swift
    internal import SwiftParser
    internal import SwiftSyntax

    extension Source.Swift.Safety.Waiver {
        public static func places(in sources: [Source.Swift.Safety.File]) -> [Source.Swift.Safety.Waiver] {
            let declarations = Declarations(viewMode: .sourceAccurate)
            let trees = sources.map { (source: $0, tree: Parser.parse(source: $0.text)) }
            for parsed in trees { declarations.walk(parsed.tree) }
            var places: [Source.Swift.Safety.Waiver] = []
            for parsed in trees {
                let reader = Reader(
                    file: parsed.source.path,
                    text: parsed.source.text,
                    tree: parsed.tree,
                    declarations: declarations
                )
                reader.walk(parsed.tree)
                places += reader.places
                if manifest(parsed.source.path), let place = tools(parsed.source) { places.append(place) }
            }
            return places.sorted { ($0.file.description, $0.line) < ($1.file.description, $1.line) }
        }

        private static func tools(_ source: Source.Swift.Safety.File) -> Source.Swift.Safety.Waiver? {
            let first = source.text.split(separator: "\n").first ?? ""
            guard first.contains("swift-tools-version"), let colon = first.firstIndex(of: ":") else { return nil }
            let version = trimmed(first[first.index(after: colon)...])
            guard let major = version.first, major < "6", !source.text.contains("swiftLanguageMode") else { return nil }
            let text = Swift.String(first)
            return .init(
                kind: .mode,
                file: source.path,
                line: 1,
                subject: "manifest",
                text: text,
                identity: identity(.mode, file: source.path, subject: "manifest", text: text, bound: [source.text])
            )
        }
    }
#endif
