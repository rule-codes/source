#if (os(macOS) || os(Linux)) && !DEBUG
    extension Allocations {
        struct Encoder: Swift.Encoder {
            var codingPath: [any CodingKey] { [] }

            var userInfo: [CodingUserInfoKey: Any] { [:] }

            func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
                KeyedEncodingContainer(Keyed<Key>())
            }

            func unkeyedContainer() -> any UnkeyedEncodingContainer {
                preconditionFailure("a counted value encodes keyed values")
            }

            func singleValueContainer() -> any SingleValueEncodingContainer {
                preconditionFailure("a counted value encodes keyed values")
            }
        }
    }

    extension Allocations.Encoder {
        struct Keyed<Key: CodingKey>: KeyedEncodingContainerProtocol {
            var codingPath: [any CodingKey] { [] }

            mutating func encodeNil(forKey key: Key) throws {}

            mutating func encode(_ value: Bool, forKey key: Key) throws {}

            mutating func encode(_ value: String, forKey key: Key) throws {}

            mutating func encode(_ value: Double, forKey key: Key) throws {}

            mutating func encode(_ value: Float, forKey key: Key) throws {}

            mutating func encode(_ value: Int, forKey key: Key) throws {}

            mutating func encode(_ value: Int8, forKey key: Key) throws {}

            mutating func encode(_ value: Int16, forKey key: Key) throws {}

            mutating func encode(_ value: Int32, forKey key: Key) throws {}

            mutating func encode(_ value: Int64, forKey key: Key) throws {}

            mutating func encode(_ value: UInt, forKey key: Key) throws {}

            mutating func encode(_ value: UInt8, forKey key: Key) throws {}

            mutating func encode(_ value: UInt16, forKey key: Key) throws {}

            mutating func encode(_ value: UInt32, forKey key: Key) throws {}

            mutating func encode(_ value: UInt64, forKey key: Key) throws {}

            mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {}

            mutating func nestedContainer<NestedKey: CodingKey>(
                keyedBy keyType: NestedKey.Type,
                forKey key: Key
            ) -> KeyedEncodingContainer<NestedKey> {
                KeyedEncodingContainer(Allocations.Encoder.Keyed<NestedKey>())
            }

            mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
                preconditionFailure("a counted value encodes no nested list")
            }

            mutating func superEncoder() -> any Swift.Encoder { Allocations.Encoder() }

            mutating func superEncoder(forKey key: Key) -> any Swift.Encoder { Allocations.Encoder() }
        }
    }
#endif
