public import Text

extension Source.Manager {

    public enum Error: Swift::Error, Hashable {

        case unregistered(Source.File.ID)

        case column(Cardinal.Error)
    }
}
