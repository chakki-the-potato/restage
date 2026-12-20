public struct InPlaceVersion: Sendable, Equatable {
    public let version: VersionDraft
    public let isManual: Bool

    public init(version: VersionDraft, isManual: Bool) {
        self.version = version
        self.isManual = isManual
    }
}

public struct ChecklistTab: Sendable, Equatable {
    public let url: String
    public var isChecked: Bool
    public let isClosed: Bool

    public init(url: String, isChecked: Bool, isClosed: Bool = false) {
        self.url = url
        self.isChecked = isChecked
        self.isClosed = isClosed
    }
}

public struct ChecklistRow: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        case open
        case minimized
        case hidden
        case closed
    }

    public let screen: Int
    public let item: ItemDraft
    public let state: State
    public let isInVersion: Bool
    public private(set) var isChecked: Bool
    public var tabs: [ChecklistTab]

    public init(
        screen: Int, item: ItemDraft, state: State, isInVersion: Bool, isChecked: Bool,
        tabs: [ChecklistTab]
    ) {
        self.screen = screen
        self.item = item
        self.state = state
        self.isInVersion = isInVersion
        self.isChecked = isChecked
        self.tabs = tabs
    }

    public mutating func setChecked(_ checked: Bool) {
        if checked, !isChecked, !isInVersion {
            tabs = tabs.map { ChecklistTab(url: $0.url, isChecked: true, isClosed: $0.isClosed) }
        }
        isChecked = checked
    }

    public var savedItem: ItemDraft {
        guard item.isBrowser else { return item }
        var result = item
        result.kind = .browser(tabs: tabs.filter(\.isChecked).map(\.url))
        return result
    }
}

public enum SaveChecklist {
    public static func inPlace(
        in config: WorkspaceConfig?, for configuration: DisplayConfiguration
    ) -> InPlaceVersion? {
        guard let config, let picked = VersionPicker.pick(from: config, for: configuration) else {
            return nil
        }
        let screens: [ScreenDraft] = DraftFromConfig.draft(from: config, version: picked.version).screens
        return InPlaceVersion(
            version: VersionDraft(editedAt: picked.version.editedAt, screens: screens),
            isManual: picked.origin == .manual)
    }

    public static func rows(
        captured: WorkspaceDraft, inPlace: InPlaceVersion?, arrivals: [ArrivedTab] = []
    ) -> [ChecklistRow] {
        let currentItems: [(screen: Int, item: ItemDraft)] = flatten(captured.screens)
        let storedItems: [(screen: Int, item: ItemDraft)] = flatten(inPlace?.version.screens ?? [])
        let pairs: [Int: Int] = ItemPairing.pairs(
            current: currentItems.map(\.item), stored: storedItems.map(\.item), arrivals: arrivals)
        let screenFor: [Int: Int] = Dictionary(
            uniqueKeysWithValues: ScreenMatcher.pairs(
                saved: inPlace?.version.screens ?? [], current: captured.screens
            ).map { ($0.saved, $0.current) })
        let checksEverything: Bool = !(inPlace?.isManual ?? false)

        var rows: [ChecklistRow] = currentItems.enumerated().map { index, entry in
            let state: ChecklistRow.State = state(of: entry.item)
            guard let storedIndex = pairs[index] else {
                let checked: Bool = checksEverything && state == .open
                return ChecklistRow(
                    screen: entry.screen, item: entry.item, state: state, isInVersion: false,
                    isChecked: checked,
                    tabs: entry.item.tabs.map { ChecklistTab(url: $0, isChecked: checked) })
            }
            let stored: (screen: Int, item: ItemDraft) = storedItems[storedIndex]
            let keepsPosition: Bool = state != .open
            return ChecklistRow(
                screen: keepsPosition ? (screenFor[stored.screen] ?? entry.screen) : entry.screen,
                item: merged(entry.item, with: stored.item, keepingPosition: keepsPosition),
                state: state, isInVersion: true, isChecked: true,
                tabs: tabs(
                    current: entry.item.tabs, stored: stored.item.tabs, checksAll: checksEverything,
                    lookup: TabLookup(app: entry.item.app, arrivals: arrivals)))
        }

        let paired: Set<Int> = Set(pairs.values)
        for (storedIndex, stored) in storedItems.enumerated() where !paired.contains(storedIndex) {
            guard let screen = screenFor[stored.screen] else { continue }
            rows.append(ChecklistRow(
                screen: screen, item: stored.item, state: .closed, isInVersion: true, isChecked: true,
                tabs: stored.item.tabs.map { ChecklistTab(url: $0, isChecked: true, isClosed: true) }))
        }
        return rows.enumerated()
            .sorted { lhs, rhs in
                lhs.element.screen != rhs.element.screen
                    ? lhs.element.screen < rhs.element.screen : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    public static func draft(from rows: [ChecklistRow], of captured: WorkspaceDraft) -> WorkspaceDraft {
        var result = captured
        result.screens = captured.screens.enumerated().map { index, screen in
            var updated = screen
            updated.items = rows.filter { $0.screen == index && $0.isChecked }.map(\.savedItem)
            return updated
        }
        result.uncheckedApps = uncheckedApps(in: rows)
        return result
    }

    static func uncheckedApps(in rows: [ChecklistRow]) -> [String] {
        let checked: [String] = rows.filter(\.isChecked).map(\.item.app)
        return rows.map(\.item.app).reduce(into: []) { result, app in
            let isKnown: Bool = (checked + result).contains { ItemPairing.sameApp($0, app) }
            if !isKnown { result.append(app) }
        }
    }

    private static func flatten(_ screens: [ScreenDraft]) -> [(screen: Int, item: ItemDraft)] {
        screens.enumerated().flatMap { index, screen in
            screen.items.map { (screen: index, item: $0) }
        }
    }

    private static func state(of item: ItemDraft) -> ChecklistRow.State {
        if item.isMinimized { return .minimized }
        if item.isHidden { return .hidden }
        return .open
    }

    private static func merged(
        _ current: ItemDraft, with stored: ItemDraft, keepingPosition: Bool
    ) -> ItemDraft {
        var result = current
        result.open = current.open ?? stored.open
        result.profile = current.profile ?? stored.profile
        result.window = current.window ?? stored.window
        if case .app(let title) = current.kind, title == nil, let storedTitle = stored.titleHint {
            result.kind = .app(title: storedTitle)
        }
        guard keepingPosition else { return result }
        result.slot = stored.slot
        result.frame = stored.frame
        result.fullscreen = stored.fullscreen
        result.overlap = nil
        return result
    }

    private static func tabs(
        current: [String], stored: [String], checksAll: Bool, lookup: TabLookup
    ) -> [ChecklistTab] {
        let matched: [Int: Int] = BrowserWindowPairing.matchedTabs(
            saved: stored, current: current.map { OpenTab(url: $0) }, lookup: lookup)
        let open: [ChecklistTab] = current.enumerated().map { index, url in
            guard let storedIndex = matched[index] else {
                return ChecklistTab(url: url, isChecked: checksAll)
            }
            let viaArrival: Bool = !TabIdentity.isSame(saved: stored[storedIndex], current: url)
            return ChecklistTab(url: viaArrival ? stored[storedIndex] : url, isChecked: true)
        }
        let used: Set<Int> = Set(matched.values)
        let closed: [ChecklistTab] = stored.indices.filter { !used.contains($0) }
            .map { ChecklistTab(url: stored[$0], isChecked: true, isClosed: true) }
        return open + closed
    }
}
