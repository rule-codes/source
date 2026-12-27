public import Byte
public import Text

extension Source.Manager {

    @usableFromInline
    internal struct Entry: Sendable, Hashable {
        @usableFromInline
        internal let file: Source.File

        @usableFromInline
        internal let content: [Byte]

        @usableFromInline
        internal var map: Text.Line.Map?

        @inlinable
        internal init(file: Source.File, content: [Byte]) {
            self.file = file
            self.content = content
            self.map = nil
        }
    }
}
