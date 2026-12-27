import Foundation
import Source
import Source_Standard_Library_Integration
import Testing
import Text

enum `Source.Location Codable Tests` {}

extension `Source.Location Codable Tests` {
    @Suite
    struct Test {
        @Test
        func `round trip preserves every field`() throws {
            let location = Source.Location(
                fileID: "M/F.swift",
                filePath: "/path/F.swift",
                line: 5,
                column: 10
            )
            let data = try JSONEncoder().encode(location)
            #expect(try JSONDecoder().decode(Source.Location.self, from: data) == location)
        }

        @Test
        func `round trip keeps the largest line and column`() throws {
            let location = Source.Location(
                fileID: "M/F.swift",
                line: Text.Line.Number(UInt.max),
                column: Text.Line.Column(_unchecked: Cardinal(UInt.max))
            )
            let data = try JSONEncoder().encode(location)
            #expect(try JSONDecoder().decode(Source.Location.self, from: data) == location)
        }

        @Test
        func `round trip without filePath omits the key`() throws {
            let location = Source.Location(fileID: "M/F.swift", line: 5, column: 10)
            let data = try JSONEncoder().encode(location)
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? [Swift::String: Any])
            #expect(object["filePath"] == nil)
            let decoded = try JSONDecoder().decode(Source.Location.self, from: data)
            #expect(decoded == location)
            #expect(decoded.file.path == nil)
        }

        @Test
        func `filePath encodes as its text`() throws {
            let location = Source.Location(fileID: "M/F.swift", filePath: "F.swift", line: 5, column: 10)
            let data = try JSONEncoder().encode(location)
            let object = try #require(try JSONSerialization.jsonObject(with: data) as? [Swift::String: Any])
            #expect(object["filePath"] as? Swift::String == "F.swift")
        }

        @Test(arguments: [
            #"{"fileID":"M/F.swift","filePath":"","line":1,"column":1}"#,
            #"{"fileID":"M/F.swift","filePath":"a\u0001.swift","line":1,"column":1}"#,
        ])
        func `decoding rejects a filePath that is no path`(json: Swift::String) {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(Source.Location.self, from: Data(json.utf8))
            }
        }

        @Test(arguments: [
            #"{"fileID":"M/F.swift","line":0,"column":1}"#,
            #"{"fileID":"M/F.swift","line":1,"column":0}"#,
        ])
        func `decoding rejects a zero line or column`(json: Swift::String) {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(Source.Location.self, from: Data(json.utf8))
            }
        }
    }
}
