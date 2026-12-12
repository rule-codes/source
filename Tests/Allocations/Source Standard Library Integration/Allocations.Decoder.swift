#if (os(macOS) || os(Linux)) && !DEBUG
    extension Allocations {
        struct Decoder: Swift.Decoder {
            var codingPath: [any CodingKey] { [] }

            var userInfo: [CodingUserInfoKey: Any] { [:] }

            func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
                KeyedDecodingContainer(Keyed<Key>())
            }

            func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
                throw Mismatch()
            }

            func singleValueContainer() throws -> any SingleValueDecodingContainer {
                throw Mismatch()
            }
        }
    }

    extension Allocations.Decoder {
        struct Mismatch: Swift.Error {}

        struct Keyed<Key: CodingKey>: KeyedDecodingContainerProtocol {
            var codingPath: [any CodingKey] { [] }

            var allKeys: [Key] { [] }

            func contains(_ key: Key) -> Bool { true }

            func decodeNil(forKey key: Key) throws -> Bool { false }

            func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { throw Mismatch() }

            func decode(_ type: String.Type, forKey key: Key) throws -> String { "a" }

            func decode(_ type: Double.Type, forKey key: Key) throws -> Double { throw Mismatch() }

            func decode(_ type: Float.Type, forKey key: Key) throws -> Float { throw Mismatch() }

            func decode(_ type: Int.Type, forKey key: Key) throws -> Int { 1 }

            func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { throw Mismatch() }

            func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { throw Mismatch() }

            func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { throw Mismatch() }

            func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { throw Mismatch() }

            func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { 1 }

            func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { throw Mismatch() }

            func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { throw Mismatch() }

            func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { throw Mismatch() }

            func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { throw Mismatch() }

            func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T { throw Mismatch() }

            func nestedContainer<NestedKey: CodingKey>(
                keyedBy type: NestedKey.Type,
                forKey key: Key
            ) throws -> KeyedDecodingContainer<NestedKey> {
                throw Mismatch()
            }

            func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer { throw Mismatch() }

            func superDecoder() throws -> any Swift.Decoder { Allocations.Decoder() }

            func superDecoder(forKey key: Key) throws -> any Swift.Decoder { Allocations.Decoder() }
        }
    }
#endif
