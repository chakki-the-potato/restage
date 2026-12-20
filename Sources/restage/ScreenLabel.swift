import RestageKit

enum ScreenLabel {
    static func text(_ name: ScreenName) -> String {
        let key: String
        switch name.kind {
        case .laptop: key = "screen.laptop"
        case .horizontal: key = "screen.horizontal"
        case .vertical: key = "screen.vertical"
        }
        guard let ordinal = name.ordinal else { return L10n.string(key) }
        return L10n.string(key + ".numbered", ordinal)
    }
}
