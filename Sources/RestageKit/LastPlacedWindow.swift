public struct PlacedWindow: Codable, Sendable, Equatable {
    public let windowID: Int
    public let session: String

    public init(windowID: Int, session: String) {
        self.windowID = windowID
        self.session = session
    }
}

public struct PlacedItemKey: Sendable, Equatable {
    public let configuration: DisplayConfiguration
    public let screen: String
    public let app: String
    public let ordinal: Int

    public init(configuration: DisplayConfiguration, screen: String, app: String, ordinal: Int) {
        self.configuration = configuration
        self.screen = screen
        self.app = app
        self.ordinal = ordinal
    }

    public var text: String { "\(configuration.key)|\(screen)|\(app)|\(ordinal)" }

    public static func planned(
        at position: Int, in items: [PlannedItem], screen: String,
        configuration: DisplayConfiguration
    ) -> PlacedItemKey? {
        guard items.indices.contains(position), case .place(let placement) = items[position] else {
            return nil
        }
        let ordinal: Int = items[..<position].filter { item in
            guard case .place(let other) = item else { return false }
            return other.app == placement.app
        }.count
        return PlacedItemKey(
            configuration: configuration, screen: screen, app: placement.app.rawValue,
            ordinal: ordinal)
    }

    public static func drafted(in draft: WorkspaceDraft) -> [(key: PlacedItemKey, item: ItemDraft)] {
        zip(draft.screens, draft.screenNames).flatMap { screen, name in
            let apps: [ItemDraft] = screen.items.filter { !$0.isBrowser }
            return apps.enumerated().map { index, item in
                let ordinal: Int = apps[..<index].filter { $0.app == item.app }.count
                return (
                    key: PlacedItemKey(
                        configuration: draft.configuration, screen: name.id, app: item.app,
                        ordinal: ordinal),
                    item: item)
            }
        }
    }
}

public enum LastPlacedOrder {
    public static func remembered(_ placed: PlacedWindow?, session: String?) -> Int? {
        guard let placed, let session, placed.session == session else { return nil }
        return placed.windowID
    }

    public static func ordered(_ windowIDs: [Int?], preferring remembered: Int?) -> [Int] {
        let indices: [Int] = Array(windowIDs.indices)
        guard let remembered, let first = windowIDs.firstIndex(of: remembered) else { return indices }
        return [first] + indices.filter { $0 != first }
    }
}
