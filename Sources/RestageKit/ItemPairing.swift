import Foundation

public enum ItemPairing {
    public static func pairs(current: [ItemDraft], stored: [ItemDraft]) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var taken: Set<Int> = []

        func pair(_ currentIndex: Int, _ storedIndex: Int) {
            result[currentIndex] = storedIndex
            taken.insert(storedIndex)
        }

        let overlaps: [(current: Int, stored: Int, count: Int)] = current.indices.flatMap { currentIndex in
            stored.indices.compactMap { storedIndex -> (current: Int, stored: Int, count: Int)? in
                let count: Int = sharedTabs(current[currentIndex], stored[storedIndex])
                return count > 0 ? (currentIndex, storedIndex, count) : nil
            }
        }
        for candidate in overlaps.sorted(by: { $0.count > $1.count })
        where result[candidate.current] == nil && !taken.contains(candidate.stored) {
            pair(candidate.current, candidate.stored)
        }

        for (storedIndex, item) in stored.enumerated() where !taken.contains(storedIndex) {
            guard let title = item.titleHint, !title.isEmpty,
                  let match = current.indices.first(where: { index in
                      result[index] == nil && sameApp(current[index].app, item.app)
                          && current[index].titleHint == title
                  }) else { continue }
            pair(match, storedIndex)
        }

        for (storedIndex, item) in stored.enumerated() where !taken.contains(storedIndex) {
            guard let match = current.indices.first(where: { index in
                result[index] == nil && sameApp(current[index].app, item.app)
                    && !bothHaveTabs(current[index], item)
            }) else { continue }
            pair(match, storedIndex)
        }
        return result
    }

    public static func sameApp(_ lhs: String, _ rhs: String) -> Bool {
        lhs.caseInsensitiveCompare(rhs) == .orderedSame
    }

    public static func tabKey(_ url: String) -> String {
        URLNormalizer.normalize(url)
    }

    static func sharedTabs(_ lhs: ItemDraft, _ rhs: ItemDraft) -> Int {
        guard lhs.isBrowser, rhs.isBrowser, sameApp(lhs.app, rhs.app) else { return 0 }
        var remaining: [String] = rhs.tabs.map(tabKey)
        return lhs.tabs.map(tabKey).reduce(0) { count, key in
            guard let index = remaining.firstIndex(of: key) else { return count }
            remaining.remove(at: index)
            return count + 1
        }
    }

    private static func bothHaveTabs(_ lhs: ItemDraft, _ rhs: ItemDraft) -> Bool {
        !lhs.tabs.isEmpty && !rhs.tabs.isEmpty
    }
}
