import Foundation

public enum ItemPairing {
    public static func pairs(
        current: [ItemDraft], stored: [ItemDraft], arrivals: [ArrivedTab] = []
    ) -> [Int: Int] {
        var result: [Int: Int] = [:]
        var taken: Set<Int> = []

        func pair(_ currentIndex: Int, _ storedIndex: Int) {
            result[currentIndex] = storedIndex
            taken.insert(storedIndex)
        }

        let storedBrowsers: [Int] = stored.indices.filter { stored[$0].isBrowser }
        let currentBrowsers: [Int] = current.indices.filter { current[$0].isBrowser }
        let browserPairs: [BrowserWindowPair] = BrowserWindowPairing.pairs(
            saved: storedBrowsers.map { BrowserWindowTabs(app: stored[$0].app, urls: stored[$0].tabs) },
            current: currentBrowsers.map {
                BrowserWindowTabs(app: current[$0].app, urls: current[$0].tabs)
            },
            arrivals: arrivals)
        for browserPair in browserPairs {
            pair(currentBrowsers[browserPair.current], storedBrowsers[browserPair.saved])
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

    private static func bothHaveTabs(_ lhs: ItemDraft, _ rhs: ItemDraft) -> Bool {
        !lhs.tabs.isEmpty && !rhs.tabs.isEmpty
    }
}
