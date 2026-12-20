public struct BrowserWindowTabs: Sendable, Equatable {
    public let app: String
    public let tabs: [OpenTab]

    public init(app: String, tabs: [OpenTab]) {
        self.app = app
        self.tabs = tabs
    }

    public init(app: String, urls: [String]) {
        self.init(app: app, tabs: urls.map { OpenTab(url: $0) })
    }
}

public struct BrowserWindowPair: Sendable, Equatable {
    public let saved: Int
    public let current: Int
    public let overlap: Int

    public init(saved: Int, current: Int, overlap: Int) {
        self.saved = saved
        self.current = current
        self.overlap = overlap
    }
}

public enum BrowserWindowPairing {
    public static func pairs(
        saved: [BrowserWindowTabs], current: [BrowserWindowTabs], arrivals: [ArrivedTab] = [],
        session: String? = nil
    ) -> [BrowserWindowPair] {
        let candidates: [BrowserWindowPair] = saved.indices.flatMap { savedIndex in
            current.indices.compactMap { currentIndex -> BrowserWindowPair? in
                let count: Int = overlap(
                    saved: saved[savedIndex], current: current[currentIndex],
                    lookup: TabLookup(
                        app: current[currentIndex].app, session: session, arrivals: arrivals))
                return count > 0
                    ? BrowserWindowPair(saved: savedIndex, current: currentIndex, overlap: count) : nil
            }
        }
        let ordered: [BrowserWindowPair] = candidates.sorted { lhs, rhs in
            if lhs.overlap != rhs.overlap { return lhs.overlap > rhs.overlap }
            if lhs.saved != rhs.saved { return lhs.saved < rhs.saved }
            return lhs.current < rhs.current
        }
        var takenSaved: Set<Int> = []
        var takenCurrent: Set<Int> = []
        var result: [BrowserWindowPair] = []
        for candidate in ordered
        where !takenSaved.contains(candidate.saved) && !takenCurrent.contains(candidate.current) {
            takenSaved.insert(candidate.saved)
            takenCurrent.insert(candidate.current)
            result.append(candidate)
        }
        return result
    }

    public static func overlap(
        saved: BrowserWindowTabs, current: BrowserWindowTabs, lookup: TabLookup
    ) -> Int {
        guard ItemPairing.sameApp(saved.app, current.app) else { return 0 }
        return matchedTabs(saved: saved.tabs.map(\.url), current: current.tabs, lookup: lookup)
            .count
    }

    public static func matchedTabs(
        saved: [String], current: [OpenTab], lookup: TabLookup
    ) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var taken: Set<Int> = []
        for (currentIndex, tab) in current.enumerated() {
            guard let savedIndex = saved.indices.first(where: { index in
                !taken.contains(index) && TabIdentity.matches(saved: saved[index], tab: tab, lookup: lookup)
            }) else { continue }
            taken.insert(savedIndex)
            result[currentIndex] = savedIndex
        }
        return result
    }
}
