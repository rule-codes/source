#if SwiftSyntax
    public import Cardinal
    internal import ECMA_48
    public import Path
    internal import Product_Macro
    public import Source
    public import Source_Swift
    internal import Standard_Library_Extensions
    public import Text

    extension Source.Swift.Rename {
        @Memberwise
        public struct Site: Sendable, Hashable {
            public let path: Path::Path
            public let line: Text.Line.Number
            public let column: Text.Line.Column
            public let old: Swift.String
            public let new: Swift.String
            @Default(false)
            public let rewrite: Swift.Bool
        }
    }

    extension Source.Swift.Rename.Site {
        public static func all(in output: Swift.String, marker: Swift.String) -> [Source.Swift.Rename.Site] {
            var seen: Swift.Set<Self> = []
            var sites: [Self] = []
            for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
                guard let site = Self(line: ECMA.`48`.Control.stripping(line), marker: marker), seen.insert(site).inserted else { continue }
                sites.append(site)
            }
            return sites
        }

        private static let severities = [": warning: '", ": error: '"]

        private static let phrases = [
            "' is deprecated: renamed to '",
            "' is deprecated: replaced by '",
            "' has been renamed to '",
            "' has been replaced by '",
        ]

        private static let markers: [(Swift.String, Swift.String)] = severities.flatMap { severity in
            phrases.map { (severity, $0) }
        }

        private init?(line: Swift.String, marker: Swift.String) {
            for (severity, renamed) in Self.markers {
                guard let head = Source.Swift.Rename.Halves(line[...], around: severity),
                    let names = Source.Swift.Rename.Halves(head.after, around: renamed),
                    let new = Source.Swift.Rename.Halves(names.after, around: "'")?.before, !new.isEmpty,
                    let (path, number, column) = Self.place(head.before)
                else { continue }
                self.init(path: path, line: number, column: column, old: Swift.String(names.before), new: Swift.String(new))
                return
            }
            guard let head = Self.severities.lazy.compactMap({ Source.Swift.Rename.Halves(line[...], around: $0) }).first,
                let names = Source.Swift.Rename.Halves(head.after, around: "' is deprecated: \(marker)")
            else { return nil }
            let text = Source.Swift.Rename.Halves(names.after, around: " [#")?.before ?? names.after
            guard !text.isEmpty, let (path, number, column) = Self.place(head.before) else { return nil }
            self.init(path: path, line: number, column: column, old: Swift.String(names.before), new: Swift.String(text), rewrite: true)
        }

        private static func place(
            _ head: Swift.Substring
        ) -> (Path::Path, Text.Line.Number, Text.Line.Column)? {
            let place = head.split(separator: ":", omittingEmptySubsequences: false)
            guard place.count >= 3, let column = place.last.flatMap({ Swift.UInt($0) }),
                let number = place.dropLast().last.flatMap({ Swift.UInt($0) })
            else { return nil }
            let path: Path::Path
            do throws(Path::Path.Error) {
                path = try Path::Path(validating: place.dropLast(2).joined(separator: ":"))
            } catch {
                return nil
            }
            return (path, Text.Line.Number(number), Text.Line.Column(_unchecked: Cardinal(column)))
        }
    }
#endif
