public struct SavedBrowserWindow: Sendable, Equatable {
    public let tabs: [String]
    public let sharesFrontWindow: Bool

    public init(tabs: [String], sharesFrontWindow: Bool = false) {
        self.tabs = tabs
        self.sharesFrontWindow = sharesFrontWindow
    }
}

public struct TabSource: Sendable, Equatable {
    public let saved: Int
    public let window: Int
    public let tab: Int

    public init(saved: Int, window: Int, tab: Int) {
        self.saved = saved
        self.window = window
        self.tab = tab
    }
}

public struct BrowserWindowTask: Sendable, Equatable {
    public enum Target: Sendable, Equatable {
        case current(Int)
        case newWindow
        case alreadyOpen
    }

    public let target: Target
    public let moves: [TabSource]
    public let missing: [Int]

    public init(target: Target, moves: [TabSource], missing: [Int]) {
        self.target = target
        self.moves = moves
        self.missing = missing
    }
}

public enum BrowserRunPlanning {
    private struct TabSpot: Hashable {
        let window: Int
        let tab: Int
    }

    public static func plan(
        saved: [SavedBrowserWindow], current: [[OpenTab]], lookup: TabLookup,
        fixed: [Int: Int] = [:], canMoveTabs: Bool
    ) -> [BrowserWindowTask] {
        let paired: [Int: Int] = pairs(saved: saved, current: current, lookup: lookup, fixed: fixed)
        var claimed: Set<TabSpot> = []
        for (savedIndex, currentIndex) in paired {
            for tab in matched(saved[savedIndex], in: current[currentIndex], lookup: lookup).keys {
                claimed.insert(TabSpot(window: currentIndex, tab: tab))
            }
        }

        var used: Set<TabSpot> = []
        return saved.indices.map { savedIndex in
            let window: SavedBrowserWindow = saved[savedIndex]
            let target: Int? = paired[savedIndex]
                ?? (window.sharesFrontWindow && !current.isEmpty ? 0 : nil)
            var present: Set<Int> = []
            if let target {
                for (tab, savedTab) in matched(window, in: current[target], lookup: lookup) {
                    present.insert(savedTab)
                    claimed.insert(TabSpot(window: target, tab: tab))
                }
            }

            var moves: [TabSource] = []
            var missing: [Int] = []
            for tabIndex in window.tabs.indices where !present.contains(tabIndex) {
                let instances: [TabSpot] = current.indices.filter { $0 != target }.flatMap { other in
                    current[other].indices
                        .filter { TabIdentity.matches(
                            saved: window.tabs[tabIndex], tab: current[other][$0], lookup: lookup) }
                        .map { TabSpot(window: other, tab: $0) }
                }
                guard !instances.isEmpty else {
                    missing.append(tabIndex)
                    continue
                }
                guard canMoveTabs,
                      let free = instances.first(where: { !claimed.contains($0) && !used.contains($0) })
                else { continue }
                used.insert(free)
                moves.append(TabSource(saved: tabIndex, window: free.window, tab: free.tab))
            }

            if let target {
                return BrowserWindowTask(target: .current(target), moves: moves, missing: missing)
            }
            let nothingToDo: Bool = moves.isEmpty && missing.isEmpty
            return BrowserWindowTask(
                target: nothingToDo ? .alreadyOpen : .newWindow, moves: moves, missing: missing)
        }
    }

    public static func reorder(matched: [Int: Int], tabCount: Int) -> [Int] {
        let inPlace: [Int] = matched.keys.sorted().compactMap { matched[$0] }
        guard inPlace != inPlace.sorted() else { return [] }
        var order: [Int] = Array(0..<tabCount)
        var positions: [Int] = []
        for (currentIndex, _) in matched.sorted(by: { $0.value < $1.value }) {
            guard let position = order.firstIndex(of: currentIndex) else { continue }
            positions.append(position)
            order.remove(at: position)
            order.append(currentIndex)
        }
        return positions
    }

    private static func pairs(
        saved: [SavedBrowserWindow], current: [[OpenTab]], lookup: TabLookup, fixed: [Int: Int]
    ) -> [Int: Int] {
        let kept: [Int: Int] = fixed.filter { saved.indices.contains($0.key) && current.indices.contains($0.value) }
        let freeSaved: [Int] = saved.indices.filter { kept[$0] == nil }
        let takenCurrent: Set<Int> = Set(kept.values)
        let freeCurrent: [Int] = current.indices.filter { !takenCurrent.contains($0) }
        let found: [BrowserWindowPair] = BrowserWindowPairing.pairs(
            saved: freeSaved.map { BrowserWindowTabs(app: lookup.app, urls: saved[$0].tabs) },
            current: freeCurrent.map { BrowserWindowTabs(app: lookup.app, tabs: current[$0]) },
            arrivals: lookup.arrivals, session: lookup.session)
        var result: [Int: Int] = kept
        for pair in found {
            result[freeSaved[pair.saved]] = freeCurrent[pair.current]
        }
        return result
    }

    private static func matched(
        _ window: SavedBrowserWindow, in tabs: [OpenTab], lookup: TabLookup
    ) -> [Int: Int] {
        BrowserWindowPairing.matchedTabs(saved: window.tabs, current: tabs, lookup: lookup)
    }
}
